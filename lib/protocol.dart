/// The course's newline-delimited ASCII protocol. No BLE or cloud required.
class LineFramer {
  String _line = '';
  bool _discard = false;
  List<String> add(String chunk) {
    final lines = <String>[];
    for (final code in chunk.codeUnits) {
      if (code == 10) {
        if (!_discard && _line.isNotEmpty) lines.add(_line);
        _line = ''; _discard = false;
      } else if (code == 13) {
        continue;
      } else if (!_discard) {
        if (code < 32 || code > 126 || _line.length >= 128) {
          _line = ''; _discard = true;
        } else {
          _line += String.fromCharCode(code);
        }
      }
    }
    return lines;
  }
  void reset() { _line = ''; _discard = false; }
}

class BoardMessage {
  final String key, value;
  const BoardMessage(this.key, this.value);
  static BoardMessage? parse(String line) {
    final i = line.indexOf(':');
    if (i <= 0) return null;
    final key = line.substring(0, i), value = line.substring(i + 1);
    switch (key) {
      case 'TEMP':
        final n = double.tryParse(value);
        if (n == null || !n.isFinite || !RegExp(r'^-?\d+\.\d$').hasMatch(value)) return null;
      case 'LAMP': case 'PLUG': case 'ALARM':
        if (value != '0' && value != '1') return null;
      case 'DOOR':
        if (value != 'OPEN' && value != 'CLOSED') return null;
      case 'ACK': case 'ERR':
        if (value.isEmpty) return null;
      default: return null;
    }
    return BoardMessage(key, value);
  }
}

class DoorEvent {
  final bool open;
  final DateTime time;
  final String device;
  const DoorEvent(this.open, this.time, this.device);
  Map<String, dynamic> toJson() => {'open': open, 'time': time.toIso8601String(), 'device': device};
  factory DoorEvent.fromJson(Map<String, dynamic> json) => DoorEvent(json['open'] as bool, DateTime.parse(json['time'] as String), json['device'] as String);
}
