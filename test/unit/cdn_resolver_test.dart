import 'package:flutter_test/flutter_test.dart';
import 'package:desky/core/cdn/cdn_resolver.dart';

void main() {
  group('CdnResolver.defaultStudiconAsset', () {
    test('recently stopped member keeps the clock asset', () {
      expect(
        CdnResolver.defaultStudiconAsset(
          StudiconPose.normal1,
          isStudying: false,
          recentlyStudied: true,
        ),
        endsWith('ic_user_off_s.png'),
      );
    });

    test('member stopped over an hour ago uses the out asset', () {
      expect(
        CdnResolver.defaultStudiconAsset(
          StudiconPose.normal1,
          isStudying: false,
          recentlyStudied: false,
        ),
        endsWith('ic_user_out_s.png'),
      );
    });

    test('studying member keeps the on asset', () {
      expect(
        CdnResolver.defaultStudiconAsset(
          StudiconPose.normal1,
          isStudying: true,
          recentlyStudied: false,
        ),
        endsWith('ic_user_on_s.png'),
      );
    });
  });
}
