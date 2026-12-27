package com.homecontrol.home_control;

import android.Manifest;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.BluetoothManager;
import android.bluetooth.BluetoothSocket;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import java.io.InputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodChannel;

/** Android Classic Bluetooth SPP transport. No third-party Bluetooth library. */
public class MainActivity extends FlutterActivity {
    private static final UUID SPP = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB");
    private static final int REQUEST_CONNECT = 42;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final ExecutorService readers = Executors.newCachedThreadPool();
    private final ExecutorService writers = Executors.newSingleThreadExecutor();
    private volatile Session session;
    private EventChannel.EventSink sink;
    private MethodChannel.Result permissionResult;
    private static final class Session {
        final BluetoothSocket socket;
        volatile boolean connected;
        Session(BluetoothSocket socket) { this.socket = socket; }
        void close() { try { socket.close(); } catch (IOException ignored) {} }
    }
    @Override public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        new EventChannel(engine.getDartExecutor().getBinaryMessenger(), "home_control/events")
            .setStreamHandler(new EventChannel.StreamHandler() {
                @Override public void onListen(Object args, EventChannel.EventSink events) { sink = events; }
                @Override public void onCancel(Object args) { sink = null; closeCurrent(); }
            });
        new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "home_control/bluetooth")
            .setMethodCallHandler((call, result) -> {
                try {
                    switch (call.method) {
                        case "paired":
                            if (!hasPermission()) {
                                if (permissionResult != null) { result.error("BUSY", "Permission request already open.", null); break; }
                                permissionResult = result;
                                requestPermissions(new String[]{Manifest.permission.BLUETOOTH_CONNECT}, REQUEST_CONNECT);
                            } else { listPaired(result); }
                            break;
                        case "settings":
                            startActivity(new Intent(Settings.ACTION_BLUETOOTH_SETTINGS)); result.success(null); break;
                        case "connect": connect((String) call.arguments, result); break;
                        case "disconnect": closeCurrent(); result.success(null); break;
                        case "send": send((String) call.arguments, result); break;
                        case "loadHistory": result.success(getPreferences(MODE_PRIVATE).getString("door_history", "[]")); break;
                        case "saveHistory":
                            getPreferences(MODE_PRIVATE).edit().putString("door_history", (String)call.arguments).apply();
                            result.success(null); break;
                        default: result.notImplemented();
                    }
                } catch (Exception error) { result.error("BLUETOOTH", message(error), null); }
            });
    }
    private boolean hasPermission() {
        return Build.VERSION.SDK_INT < 31 || checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED;
    }
    private BluetoothAdapter adapter() throws IOException {
        if (!hasPermission()) throw new IOException("Allow Nearby devices in Android settings.");
        BluetoothManager manager = (BluetoothManager)getSystemService(BLUETOOTH_SERVICE);
        BluetoothAdapter adapter = manager == null ? null : manager.getAdapter();
        if (adapter == null) throw new IOException("This phone has no Bluetooth adapter.");
        if (!adapter.isEnabled()) throw new IOException("Turn on Bluetooth in phone settings.");
        return adapter;
    }
    private void listPaired(MethodChannel.Result result) {
        try {
            List<Map<String,String>> list = new ArrayList<>();
            for (BluetoothDevice device : adapter().getBondedDevices()) {
                Map<String,String> item = new HashMap<>();
                String name = device.getName();
                item.put("name", name == null ? "Bluetooth device" : name);
                item.put("address", device.getAddress()); list.add(item);
            }
            list.sort((a,b) -> a.get("name").compareToIgnoreCase(b.get("name")));
            result.success(list);
        } catch (Exception e) { result.error("PAIRED", message(e), null); }
    }
    @Override public void onRequestPermissionsResult(int code, String[] permissions, int[] grants) {
        super.onRequestPermissionsResult(code, permissions, grants);
        if (code == REQUEST_CONNECT && permissionResult != null) {
            MethodChannel.Result result = permissionResult; permissionResult = null;
            if (hasPermission()) listPaired(result);
            else result.error("PERMISSION", "Nearby devices permission is required. Enable it in app settings.", null);
        }
    }
    private static String message(Exception e) { return e.getMessage() == null ? e.getClass().getSimpleName() : e.getMessage(); }
    private void emit(String type, String key, String value) {
        if (sink == null) return;
        Map<String,Object> event = new HashMap<>(); event.put("type", type);
        if (key != null) event.put(key, value);
        sink.success(event);
    }
    private void connect(String address, MethodChannel.Result result) throws IOException {
        if (session != null) throw new IOException("Disconnect the current device first.");
        BluetoothDevice device = adapter().getRemoteDevice(address);
        if (device.getBondState() != BluetoothDevice.BOND_BONDED) throw new IOException("Pair the HC-05 in Android Bluetooth settings first.");
        // Standard secure RFCOMM socket for paired SPP devices (HC-05).
        Session s = new Session(device.createRfcommSocketToServiceRecord(SPP));
        session = s;
        readers.execute(() -> {
            try {
                s.socket.connect(); s.connected = true;
                main.post(() -> { if (session == s) emit("connected", null, null); });
                InputStream input = s.socket.getInputStream();
                byte[] buffer = new byte[1024]; int n;
                while (session == s && (n = input.read(buffer)) != -1) {
                    if (n == 0) continue;
                    String chunk = new String(buffer, 0, n, StandardCharsets.US_ASCII);
                    main.post(() -> { if (session == s) emit("data", "data", chunk); });
                }
                fail(s, "Bluetooth connection closed.");
            } catch (Exception e) { fail(s, message(e)); }
            finally { s.close(); }
        });
        result.success(null);
    }
    private void send(String command, MethodChannel.Result result) throws IOException {
        final Session s = session;
        if (s == null || !s.connected) throw new IOException("Not connected.");
        if (command == null || !command.matches("(?:STATUS\\?|(?:LAMP|PLUG):[01]|LIMIT:-?[0-9]{1,3})\\n")) throw new IOException("Invalid protocol command.");
        writers.execute(() -> {
            try {
                if (session != s) throw new IOException("Connection changed.");
                s.socket.getOutputStream().write(command.getBytes(StandardCharsets.US_ASCII));
                s.socket.getOutputStream().flush(); main.post(() -> result.success(null));
            } catch (Exception e) {
                main.post(() -> result.error("SEND", message(e), null)); fail(s, message(e));
            }
        });
    }
    private void fail(Session s, String message) {
        main.post(() -> { if (session == s) { session = null; s.close(); emit("disconnected", "message", message); } });
    }
    private void closeCurrent() {
        Session s = session; session = null;
        if (s != null) { s.close(); }
    }
    @Override protected void onDestroy() {
        closeCurrent(); readers.shutdownNow(); writers.shutdownNow(); sink = null;
        super.onDestroy();
    }
}
