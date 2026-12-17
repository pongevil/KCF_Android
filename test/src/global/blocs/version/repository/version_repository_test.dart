import 'package:bs_mobile/src/core/network/api_client.dart';
import 'package:bs_mobile/src/global/blocs/version/repository/version_repository.dart';
import 'package:bs_mobile/src/global/local/app_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockApiClient extends Mock implements ApiClient {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('checks the public version endpoint for a Legacy session', () async {
    FlutterSecureStorage.setMockInitialValues({'token': 'legacy-session'});
    PackageInfo.setMockInitialValues(
      appName: 'KCF WM3',
      packageName: 'app.bsmobile.bsmobile',
      version: '1.0.6',
      buildNumber: '1',
      buildSignature: '',
    );
    const path = 'WM3_API_Mobile/api/AppVersion/checkversion';
    final client = _MockApiClient();
    when(
      () => client.get(
        path,
        queryParameters: const {'version': '1.0.6'},
        useAuth: false,
      ),
    ).thenAnswer(
      (_) async => Response(
        requestOptions: RequestOptions(path: path),
        data: {
          'message_code': 0,
          'message_text': 'NEED TO UPDATED',
          'isUpdated': true,
          'is_force_update': false,
        },
      ),
    );

    final status = await VersionRepository(client).fetchVersionStatus();

    expect(status.messageCode, 0);
    expect(status.isUpdateAvailable, isTrue);
    expect(status.isForceUpdate, isFalse);
  });

  test('builds the APK download URL from the configured server', () async {
    await AppStorage.setApi('http://172.16.250.102');
    final repository = VersionRepository(ApiClient());

    final url = await repository.buildDownloadUrl();

    expect(
      url,
      'http://172.16.250.102/WM3_API_Mobile/api/AppVersion/downloadApp',
    );
  });

  test(
    'does not duplicate a trailing slash in the configured server',
    () async {
      await AppStorage.setApi('http://server.example/');
      final repository = VersionRepository(ApiClient());

      final url = await repository.buildDownloadUrl();

      expect(
        url,
        'http://server.example/WM3_API_Mobile/api/AppVersion/downloadApp',
      );
    },
  );
}
