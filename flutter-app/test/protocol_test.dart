import 'package:flutter_test/flutter_test.dart';
import 'package:home_control/protocol.dart';
void main() {
  test('fragments and multiple messages', () {
    final f = LineFramer();
    expect(f.add('TEMP:2'), isEmpty);
    expect(f.add('4.1\r\nDOOR:OPEN\nAL'), ['TEMP:24.1','DOOR:OPEN']);
    expect(f.add('ARM:1\n'), ['ALARM:1']);
  });
  test('overflow drops a complete invalid frame', () {
    final f = LineFramer();
    expect(f.add('${List.filled(129, 'X').join()}\nLAMP:1\n'), ['LAMP:1']);
  });
  test('valid firmware messages', () {
    for (final line in ['TEMP:24.1','TEMP:-5.0','LAMP:0','PLUG:1','DOOR:CLOSED','ALARM:1','ACK:LIMIT:30','ERR:LAMP:2']) {
      expect(BoardMessage.parse(line), isNotNull);
    }
  });
  test('malformed messages rejected', () {
    for (final line in ['TEMP:NaN','TEMP:Infinity','TEMP:abc','TEMP:1','DOOR:1','LAMP:2','PLUG:true','UNKNOWN:1','ACK:','STATUS?']) {
      expect(BoardMessage.parse(line), isNull);
    }
  });
  test('door log round trip', () {
    final event = DoorEvent(true, DateTime(2026,12,15,12), 'HC-05');
    final copy = DoorEvent.fromJson(event.toJson());
    expect(copy.time, event.time); expect(copy.open, true); expect(copy.device, 'HC-05');
  });
}
