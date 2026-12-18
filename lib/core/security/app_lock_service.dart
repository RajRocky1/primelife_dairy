import 'package:local_auth/local_auth.dart';

class AppLockService {
  final LocalAuthentication _authentication = LocalAuthentication();

  Future<bool> authenticate() async {
    try {
      final supported = await _authentication.isDeviceSupported();

      if (!supported) {
        return false;
      }

      return await _authentication.authenticate(
        localizedReason: 'Unlock PrimeLife Dairy',
        biometricOnly: false,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: false,
      );
    } catch (_) {
      return false;
    }
  }
}
