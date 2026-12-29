import 'package:flutter_chrome_cast/flutter_chrome_cast.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kashou/services/cast_service.dart';

GoogleCastSession session(GoogleCastConnectState state) =>
    GoogleCastSessionAndroid(
      device: null,
      sessionID: '1',
      connectionState: state,
      currentDeviceMuted: false,
      currentDeviceVolume: 1,
      deviceStatusText: '',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a short cast drop keeps the session', () {
    final cast = CastService.instance;
    cast.onSession(session(GoogleCastConnectState.connecting));
    expect(cast.isCasting, isFalse);
    cast.onSession(session(GoogleCastConnectState.connected));
    expect(cast.isCasting, isTrue);
    cast.onSession(session(GoogleCastConnectState.disconnected));
    expect(cast.isCasting, isTrue);
    cast.onSession(session(GoogleCastConnectState.connected));
    cast.onSession(session(GoogleCastConnectState.disconnecting));
    cast.onSession(session(GoogleCastConnectState.disconnected));
    expect(cast.isCasting, isFalse);
  });
}
