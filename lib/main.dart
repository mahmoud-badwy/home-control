import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'controller.dart';

const ink = Color(0xFF101E29), panel = Color(0xFF192C39), mint = Color(0xFFA4F4CF), muted = Color(0xFF9AB0BC), coral = Color(0xFFFFA49B);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HomeControl());
}
class HomeControl extends StatelessWidget {
  const HomeControl({super.key});
  @override Widget build(BuildContext context) => MaterialApp(
    title: 'Home Control', debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, brightness: Brightness.dark, scaffoldBackgroundColor: ink,
      colorScheme: const ColorScheme.dark(primary: mint, onPrimary: ink, surface: panel, onSurface: Colors.white, error: coral),
      fontFamily: 'sans-serif', navigationBarTheme: const NavigationBarThemeData(backgroundColor: panel, indicatorColor: Color(0xFF38564E)),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)))),
      inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: ink, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)))),
    home: const HomeScreen(),
  );
}
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override State<HomeScreen> createState() => _HomeScreenState();
}
class _HomeScreenState extends State<HomeScreen> {
  final c = HomeController();
  int page = 0;
  int visibleHistory = 100;
  bool picking = false;
  @override void initState() { super.initState(); c.start(); }
  @override void dispose() { c.dispose(); super.dispose(); }
  Future<void> pickDevice() async {
    if (picking || c.connection != 'disconnected') return;
    setState(() => picking = true);
    try {
      final devices = await c.paired();
      if (!mounted) return;
      final device = await showModalBottomSheet<PairedDevice>(context: context, isScrollControlled: true, showDragHandle: true, builder: (ctx) => SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 24), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Connect your home', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8), const Text('Pair HC-05 in Android Bluetooth settings first. Select it below.', style: TextStyle(color: muted)), const SizedBox(height: 14),
        if (devices.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Text('No paired devices yet.')),
        Flexible(child: ListView(shrinkWrap: true, children: [for (final d in devices) ListTile(contentPadding: EdgeInsets.zero, leading: const CircleAvatar(backgroundColor: ink, child: Icon(Icons.bluetooth, color: mint)), title: Text(d.name), subtitle: Text(d.address), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.pop(ctx, d))])),
        const SizedBox(height: 12), OutlinedButton.icon(onPressed: () { Navigator.pop(ctx); openSettings(); }, icon: const Icon(Icons.settings_bluetooth), label: const Text('Bluetooth settings')),
      ]))));
      if (device != null && mounted) await c.connect(device);
    } on PlatformException catch (e) { if (mounted) showNotice(e.message ?? 'Bluetooth unavailable.'); }
    catch (_) { if (mounted) showNotice('Could not load paired devices.'); }
    finally { if (mounted) setState(() => picking = false); }
  }
  Future<void> openSettings() async { try { await c.bluetoothSettings(); } catch (_) { if (mounted) showNotice('Open Bluetooth settings on your phone.'); } }
  void showNotice(String message) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message))); }
  Future<void> editLimit() async {
    final field = TextEditingController(text: (c.limit ?? 30).toString());
    final form = GlobalKey<FormState>();
    final value = await showDialog<int>(context: context, builder: (ctx) => AlertDialog(title: const Text('Temperature limit'), content: Form(key: form, child: TextFormField(controller: field, autofocus: true, keyboardType: const TextInputType.numberWithOptions(signed: true), decoration: const InputDecoration(labelText: 'Limit', suffixText: '°C', helperText: 'Whole number, −999 to 999'), validator: (v) { final n = int.tryParse(v ?? ''); return n == null || n < -999 || n > 999 ? 'Enter a whole number in range' : null; })), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')), FilledButton(onPressed: () { if (form.currentState!.validate()) Navigator.pop(ctx, int.parse(field.text)); }, child: const Text('Apply'))]));
    field.dispose();
    if (value != null && mounted) await c.command('LIMIT', '$value');
  }
  Future<void> clearLog() async {
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Clear door history?'), content: const Text('This removes the saved events on this phone.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear'))]));
    if (confirm == true) await c.clearHistory();
  }
  @override Widget build(BuildContext context) => ListenableBuilder(listenable: c, builder: (context, _) => Scaffold(
    body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: CustomScrollView(slivers: [
      SliverPadding(padding: const EdgeInsets.fromLTRB(22, 18, 22, 12), sliver: SliverToBoxAdapter(child: Row(children: [
        Container(width: 48, height: 48, decoration: BoxDecoration(color: mint, borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.home_rounded, color: ink, size: 30)), const SizedBox(width: 12),
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('HOME / CONTROL', style: TextStyle(color: muted, fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w700)), Text('Smart living', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800))])),
        IconButton(tooltip: 'Refresh board status', onPressed: c.connected && !c.syncing && c.pending.isEmpty ? c.sync : null, icon: const Icon(Icons.sync_rounded)),
      ]))),
      SliverPadding(padding: const EdgeInsets.fromLTRB(22, 0, 22, 28), sliver: SliverToBoxAdapter(child: page == 0 ? dashboard() : page == 1 ? activity() : settings())),
    ])))),
    bottomNavigationBar: NavigationBar(selectedIndex: page, onDestinationSelected: (v) => setState(() => page = v), destinations: const [NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard_rounded), label: 'Overview'), NavigationDestination(icon: Icon(Icons.history_rounded), label: 'Activity'), NavigationDestination(icon: Icon(Icons.tune_rounded), label: 'Settings')]),
  ));
  Widget dashboard() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    connectionCard(), const SizedBox(height: 16),
    if (c.notice != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: info(c.notice!, Icons.info_outline)),
    if (c.connected && !c.ready) Padding(padding: const EdgeInsets.only(bottom: 12), child: info(c.syncing ? 'Synchronizing board status…' : 'Waiting for live readings. Refresh if needed.', Icons.sync)),
    if (c.fresh && c.alarm == true) Padding(padding: const EdgeInsets.only(bottom: 12), child: info('Temperature is above the board limit.', Icons.warning_amber_rounded, color: coral)),
    temperatureCard(), const SizedBox(height: 22),
    section('Appliances', '02 / RELAYS'), const SizedBox(height: 10),
    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: appliance('Lamp', 'LAMP', Icons.lightbulb_outline_rounded, c.lamp)), const SizedBox(width: 12), Expanded(child: appliance('Power plug', 'PLUG', Icons.electrical_services_rounded, c.plug))]),
    const SizedBox(height: 10), const Text('Lamp shows relay state; the parallel manual switch can keep it on.', style: TextStyle(fontSize: 11, color: muted)),
    const SizedBox(height: 22), section('Home security', '01 / SENSOR'), const SizedBox(height: 10), doorCard(),
  ]);
  Widget connectionCard() => Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), gradient: const LinearGradient(colors: [Color(0xFF23463F), Color(0xFF1A303A)]), border: Border.all(color: const Color(0xFF38564E))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [const Icon(Icons.bluetooth_rounded, color: mint, size: 26), const SizedBox(width: 10), Expanded(child: Text(c.connected ? c.deviceName : c.connection == 'connecting' ? 'Connecting…' : 'Your home, connected', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17))), if (c.connected) const Icon(Icons.check_circle, color: mint)]), const SizedBox(height: 8), Text(c.connected ? (c.ready ? 'Live • Tiva C LaunchPad' : 'Connected • waiting for board') : 'Bluetooth Classic · HC-05', style: const TextStyle(color: muted, fontSize: 13)), const SizedBox(height: 14), SizedBox(width: double.infinity, child: c.connection == 'disconnected' ? FilledButton.icon(onPressed: picking ? null : pickDevice, icon: const Icon(Icons.bluetooth_searching), label: Text(picking ? 'Opening devices…' : 'Connect device')) : OutlinedButton.icon(onPressed: c.disconnect, icon: const Icon(Icons.bluetooth_disabled), label: Text(c.connected ? 'Disconnect' : 'Cancel connection')))]));
  Widget temperatureCard() => Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(borderRadius: BorderRadius.circular(25), color: panel, border: Border.all(color: const Color(0xFF304550))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [const Icon(Icons.device_thermostat, color: mint), const SizedBox(width: 8), const Expanded(child: Text('Room temperature', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))), tag(c.fresh ? 'LIVE' : 'OFFLINE', c.fresh ? mint : muted)]), const SizedBox(height: 12),
    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(c.fresh ? c.temperature!.toStringAsFixed(1) : '—', style: const TextStyle(fontSize: 57, fontWeight: FontWeight.w300, height: 1.1, letterSpacing: -2)), const Padding(padding: EdgeInsets.only(bottom: 7, left: 5), child: Text('°C', style: TextStyle(color: muted, fontSize: 26))), const Spacer(), const Icon(Icons.wb_sunny_outlined, color: mint, size: 40)]),
    const SizedBox(height: 14), SizedBox(height: 66, width: double.infinity, child: c.fresh && c.samples.length >= 2 ? CustomPaint(painter: Sparkline(List.of(c.samples))) : const Center(child: Text('Waiting for live sensor data', style: TextStyle(color: muted, fontSize: 12)))),
    const Divider(color: Color(0xFF344A56)), Row(children: [Expanded(child: Text(c.limit == null ? 'Limit: not confirmed' : 'Limit: ${c.limit} °C', style: const TextStyle(color: muted))), TextButton.icon(onPressed: c.ready && !c.pending.containsKey('LIMIT') ? editLimit : null, icon: const Icon(Icons.tune, size: 18), label: Text(c.pending.containsKey('LIMIT') ? 'Sending…' : 'Set limit'))]),
  ]));
  Widget appliance(String label, String key, IconData icon, bool? state) {
    final known = c.fresh && state != null && !c.syncing;
    final on = known && state == true, pending = c.pending.containsKey(key);
    return Container(padding: const EdgeInsets.all(15), decoration: BoxDecoration(color: on ? const Color(0xFF25473E) : panel, borderRadius: BorderRadius.circular(21), border: Border.all(color: on ? const Color(0xFF527D69) : const Color(0xFF304550))), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, color: on ? mint : muted, size: 31), const SizedBox(height: 13), Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)), Text(pending ? 'Confirming…' : !known ? 'Unknown' : on ? 'Relay on' : 'Relay off', style: TextStyle(color: on ? mint : muted, fontSize: 12)), const SizedBox(height: 9), Switch(value: on, onChanged: c.ready && !pending ? (v) => c.command(key, v ? '1' : '0') : null)]));
  }
  Widget doorCard() {
    final known = c.fresh && c.doorOpen != null, open = known && c.doorOpen == true;
    return Container(padding: const EdgeInsets.all(17), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(21)), child: Row(children: [Container(width: 50, height: 50, decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(15)), child: Icon(open ? Icons.door_front_door_outlined : Icons.lock_outline, color: !known ? muted : open ? coral : mint)), const SizedBox(width: 13), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Front door', style: TextStyle(fontWeight: FontWeight.w700)), Text(!known ? 'Unknown' : open ? 'Open' : 'Closed', style: TextStyle(color: !known ? muted : open ? coral : mint))])), IconButton(tooltip: 'Door history', onPressed: () => setState(() => page = 1), icon: const Icon(Icons.chevron_right))]));
  }
  Widget activity() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [section('Door activity', '${c.history.length} EVENTS'), const SizedBox(height: 12), const Text('Events are timestamped on this phone while connected. Stored locally, even after closing the app.', style: TextStyle(color: muted)), const SizedBox(height: 12), if (c.history.isEmpty) info('No door movements recorded yet. Connect and open or close the door.', Icons.history), if (c.history.isNotEmpty) Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: clearLog, icon: const Icon(Icons.delete_outline), label: const Text('Clear history'))),
    // Bound the on-screen list for smooth scrolling; the complete log is retained.
    for (final e in c.history.take(visibleHistory)) Padding(padding: const EdgeInsets.only(bottom: 8), child: Container(decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16)), child: ListTile(leading: Icon(e.open ? Icons.door_front_door_outlined : Icons.lock_outline, color: e.open ? coral : mint), title: Text(e.open ? 'Door opened' : 'Door closed'), subtitle: Text('${e.device} · ${e.time.toLocal().toString().substring(0, 19)}')))),
    if (c.history.length > visibleHistory) TextButton(onPressed: () => setState(() => visibleHistory += 100), child: const Text('Show more events')),
    if (c.history.isNotEmpty) OutlinedButton.icon(onPressed: () async { await Clipboard.setData(ClipboardData(text: 'time,device,state\n${c.history.map((e) => '${e.time.toIso8601String()},"${e.device.replaceAll('"', '""')}",${e.open ? 'OPEN' : 'CLOSED'}').join('\n')}')); if (mounted) showNotice('Complete history copied as CSV.'); }, icon: const Icon(Icons.copy), label: const Text('Copy history (CSV)')),
  ]);
  Widget settings() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [section('Settings', 'SYSTEM'), const SizedBox(height: 14), connectionCard(), const SizedBox(height: 14), ListTile(leading: const Icon(Icons.settings_bluetooth), title: const Text('Pair or manage devices'), subtitle: const Text('Open Android Bluetooth settings'), onTap: openSettings), ListTile(leading: const Icon(Icons.thermostat), title: const Text('Temperature limit'), subtitle: Text(c.limit == null ? 'Not confirmed this session' : '${c.limit} °C'), onTap: c.ready && !c.pending.containsKey('LIMIT') ? editLimit : null), const Divider(), const Text('About this project', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)), const SizedBox(height: 10), const Text('CSE322 · Home Appliances Control\nTM4C123GH6PM / HC-05 / LM35\n9600 baud · ASCII serial protocol\n\nNo internet or account needed. Door history is recorded while connected. The board does not report its current temperature-limit setting, so the app shows it only after an ACK in this session.', style: TextStyle(color: muted, height: 1.5))]);
  Widget section(String title, String detail) => Row(children: [Expanded(child: Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800))), Text(detail, style: const TextStyle(fontSize: 10, letterSpacing: 1.3, color: muted))]);
  Widget tag(String text, Color color) => Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(20)), child: Text(text, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)));
  Widget info(String text, IconData icon, {Color color = muted}) => Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14)), child: Row(children: [Icon(icon, color: color), const SizedBox(width: 10), Expanded(child: Text(text, style: TextStyle(color: color)))]));
}
class Sparkline extends CustomPainter {
  final List<double> values;
  Sparkline(this.values);
  @override void paint(Canvas canvas, Size size) {
    final min = values.reduce((a,b) => a < b ? a : b), max = values.reduce((a,b) => a > b ? a : b);
    final range = (max - min).clamp(1.0, double.infinity).toDouble();
    final path = Path();
    for (int i=0; i<values.length; i++) {
      final x = i * size.width / (values.length-1), y = size.height - 8 - (values[i]-min)/range * (size.height-16);
      if (i == 0) { path.moveTo(x,y); } else { path.lineTo(x,y); }
    }
    final fill = Path.from(path)..lineTo(size.width,size.height)..lineTo(0,size.height)..close();
    canvas.drawPath(fill, Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x554BF0AD), Color(0x004BF0AD)]).createShader(Offset.zero & size));
    canvas.drawPath(path, Paint()..color=mint..strokeWidth=2.5..style=PaintingStyle.stroke..strokeJoin=StrokeJoin.round..strokeCap=StrokeCap.round);
  }
  @override bool shouldRepaint(covariant Sparkline oldDelegate) => true;
}
