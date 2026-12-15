import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'protocol.dart';

class PairedDevice {
  final String name, address;
  const PairedDevice(this.name, this.address);
  factory PairedDevice.fromMap(Map map) => PairedDevice(map['name'] as String, map['address'] as String);
}

class HomeController extends ChangeNotifier {
  static const _api = MethodChannel('home_control/bluetooth');
  static const _events = EventChannel('home_control/events');
  final _framer = LineFramer();
  final Map<String, String> pending = {};
  final Map<String, Timer> _timeouts = {};
  final List<DoorEvent> history = [];
  final List<double> samples = [];
  StreamSubscription<dynamic>? _subscription;
  Timer? _watchdog, _connectTimeout, _syncTimeout;
  String connection = 'disconnected';
  String deviceName = '', deviceAddress = '';
  String? notice;
  bool? lamp, plug, doorOpen, alarm;
  double? temperature;
  int? limit;
  DateTime? lastTemperature;
  bool _disposed = false, _syncing = false;
  final Set<String> _snapshotKeys = {};
  bool get connected => connection == 'connected';
  bool get fresh => connected && lastTemperature != null && DateTime.now().difference(lastTemperature!) < const Duration(seconds: 5);
  bool get ready => fresh && !_syncing && lamp != null && plug != null && doorOpen != null && alarm != null;
  bool get syncing => _syncing;
  void _notify() { if (!_disposed) notifyListeners(); }
  Future<void> start() async {
    _subscription = _events.receiveBroadcastStream().listen(_onEvent, onError: (Object error) {
      _drop('Bluetooth event stream failed. Reopen the app.');
    });
    _watchdog = Timer.periodic(const Duration(seconds: 1), (_) => _notify());
    try {
      final raw = await _api.invokeMethod<String>('loadHistory');
      if (raw != null && raw.isNotEmpty) {
        final entries = jsonDecode(raw) as List;
        history.addAll(entries.map((e) => DoorEvent.fromJson(Map<String, dynamic>.from(e as Map))));
      }
    } catch (_) { notice = 'Could not load saved door history.'; }
    _notify();
  }
  Future<List<PairedDevice>> paired() async {
    final list = await _api.invokeMethod<List<dynamic>>('paired');
    return (list ?? []).map((e) => PairedDevice.fromMap(e as Map)).toList();
  }
  Future<void> bluetoothSettings() async { await _api.invokeMethod<void>('settings'); }
  Future<void> connect(PairedDevice d) async {
    if (connection != 'disconnected') return;
    _resetLive();
    deviceName = d.name; deviceAddress = d.address; notice = null;
    connection = 'connecting'; _notify();
    _connectTimeout = Timer(const Duration(seconds: 15), () async {
      if (connection != 'connecting') return;
      await disconnect(); notice = 'Connection timed out. Try again.'; _notify();
    });
    try { await _api.invokeMethod<void>('connect', d.address); }
    on PlatformException catch (e) { _drop(e.message ?? 'Connection failed.'); }
  }
  Future<void> disconnect() async {
    try { await _api.invokeMethod<void>('disconnect'); } catch (_) {}
    _drop(null);
  }
  void _resetLive() {
    _connectTimeout?.cancel(); _syncTimeout?.cancel();
    for (final timer in _timeouts.values) { timer.cancel(); }
    _timeouts.clear(); pending.clear(); _snapshotKeys.clear(); _framer.reset();
    _syncing = false; lamp = null; plug = null; doorOpen = null; alarm = null;
    temperature = null; limit = null; lastTemperature = null; samples.clear();
  }
  void _drop(String? message) {
    connection = 'disconnected'; _resetLive();
    if (message != null) notice = message;
    _notify();
  }
  void _onEvent(dynamic event) {
    if (_disposed || event is! Map) return;
    switch (event['type']) {
      case 'connected':
        if (connection != 'connecting') return;
        _connectTimeout?.cancel(); connection = 'connected'; notice = null;
        unawaited(sync());
      case 'disconnected':
        _drop(event['message'] as String?);
      case 'data':
        if (!connected) return;
        for (final line in _framer.add(event['data'] as String)) { _apply(line); }
      default: return;
    }
    _notify();
  }
  Future<void> sync() async {
    if (!connected || pending.isNotEmpty) return;
    _syncing = true; _snapshotKeys.clear(); notice = null; _notify();
    _syncTimeout?.cancel();
    _syncTimeout = Timer(const Duration(seconds: 5), () {
      if (!_syncing) return;
      _syncing = false; lamp = null; plug = null; alarm = null; notice = 'Status incomplete. Tap refresh to retry.'; _notify();
    });
    try { await _api.invokeMethod<void>('send', 'STATUS?\n'); }
    catch (_) { _syncTimeout?.cancel(); _syncing = false; lamp = null; plug = null; notice = 'Could not request status.'; _notify(); }
  }
  Future<void> command(String key, String value) async {
    if (!ready || pending.containsKey(key)) return;
    final line = '$key:$value';
    pending[key] = line; notice = null; _notify();
    _timeouts[key] = Timer(const Duration(seconds: 4), () {
      pending.remove(key); _timeouts.remove(key);
      if (key == 'LAMP') lamp = null;
      if (key == 'PLUG') plug = null;
      if (key == 'LIMIT') limit = null;
      notice = 'No confirmation for $line. Refresh status and retry.'; _notify();
    });
    try { await _api.invokeMethod<void>('send', '$line\n'); }
    catch (_) {
      _timeouts.remove(key)?.cancel(); pending.remove(key);
      if (key == 'LAMP') lamp = null;
      if (key == 'PLUG') plug = null;
      if (key == 'LIMIT') limit = null;
      notice = 'Could not send $line.'; _notify();
    }
  }
  void _apply(String line) {
    final message = BoardMessage.parse(line);
    if (message == null) return;
    final key = message.key, value = message.value;
    switch (key) {
      case 'TEMP':
        temperature = double.parse(value); lastTemperature = DateTime.now();
        samples.add(temperature!); if (samples.length > 60) samples.removeAt(0);
      case 'LAMP': lamp = value == '1';
      case 'PLUG': plug = value == '1';
      case 'ALARM': alarm = value == '1';
      case 'DOOR':
        final next = value == 'OPEN';
        // First reading after connecting is a baseline, not a door movement.
        if (doorOpen != null && doorOpen != next) {
          history.insert(0, DoorEvent(next, DateTime.now(), deviceName));
          unawaited(_saveHistory());
        }
        doorOpen = next;
      case 'ACK': case 'ERR':
        final index = value.indexOf(':');
        if (index <= 0) return;
        final commandKey = value.substring(0,index), commandValue = value.substring(index+1);
        if (pending[commandKey] != value) return;
        pending.remove(commandKey); _timeouts.remove(commandKey)?.cancel();
        if (key == 'ERR') { notice = 'Board rejected $value.'; return; }
        if (commandKey == 'LAMP') lamp = commandValue == '1';
        if (commandKey == 'PLUG') plug = commandValue == '1';
        if (commandKey == 'LIMIT') limit = int.tryParse(commandValue);
    }
    if (_syncing && {'LAMP','PLUG','DOOR','TEMP','ALARM'}.contains(key)) {
      _snapshotKeys.add(key);
      if (_snapshotKeys.length == 5) { _syncTimeout?.cancel(); _syncing = false; }
    }
  }
  Future<void> _saveHistory() async {
    try { await _api.invokeMethod<void>('saveHistory', jsonEncode(history.map((e) => e.toJson()).toList())); }
    catch (_) { notice = 'Could not save door history.'; _notify(); }
  }
  Future<void> clearHistory() async { history.clear(); _notify(); await _saveHistory(); }
  @override void dispose() {
    _disposed = true; _watchdog?.cancel(); _resetLive();
    _subscription?.cancel(); unawaited(_api.invokeMethod<void>('disconnect').catchError((Object _) {}));
    super.dispose();
  }
}
