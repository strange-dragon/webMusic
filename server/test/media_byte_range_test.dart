import 'package:test/test.dart';
import 'package:ypm_server/services/media_service.dart';

void main() {
  group('MediaByteRange', () {
    test('parses closed and open-ended ranges', () {
      expect(MediaByteRange.parse('bytes=10-19', 100)?.start, 10);
      expect(MediaByteRange.parse('bytes=10-19', 100)?.end, 19);
      expect(MediaByteRange.parse('bytes=90-', 100)?.end, 99);
    });

    test('parses suffix ranges and clamps them to the file', () {
      final suffix = MediaByteRange.parse('bytes=-20', 100);
      expect(suffix?.start, 80);
      expect(suffix?.end, 99);
      expect(suffix?.length, 20);
      expect(MediaByteRange.parse('bytes=-200', 100)?.start, 0);
    });

    test('rejects malformed and unsatisfiable ranges', () {
      expect(MediaByteRange.parse('items=0-1', 100), isNull);
      expect(MediaByteRange.parse('bytes=-0', 100), isNull);
      expect(MediaByteRange.parse('bytes=100-', 100), isNull);
      expect(MediaByteRange.parse('bytes=0-', 0), isNull);
      expect(MediaByteRange.parse('bytes=0-1,4-5', 100), isNull);
    });
  });
}
