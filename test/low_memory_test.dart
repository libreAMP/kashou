import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/utils/platform.dart';

void main() {
  test('phones under 3 gb count as low memory', () {
    expect(isLowMemory('MemTotal:        1886312 kB\nMemFree: 9 kB'), isTrue);
    expect(isLowMemory('MemTotal:       16303428 kB'), isFalse);
    expect(isLowMemory(''), isFalse);
  });
}
