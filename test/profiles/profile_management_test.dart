import 'package:flutter_test/flutter_test.dart';
import 'package:scrunchee/profiles/profile.dart';
import 'package:scrunchee/profiles/profile_management.dart';
import 'package:scrunchee/services/settings_service.dart';

import '../test_helpers/prefs.dart';

void main() {
  final me = Profile.local(id: 'me', displayName: 'Me', createdAt: DateTime(2026, 1, 1));
  final other = Profile.local(id: 'other', displayName: 'Other', createdAt: DateTime(2026, 1, 1));

  test('parse: anything but none/own is all (an older plugin sends nothing)', () {
    expect(ProfileManagement.parse('none'), ProfileManagement.none);
    expect(ProfileManagement.parse('own'), ProfileManagement.own);
    expect(ProfileManagement.parse('all'), ProfileManagement.all);
    expect(ProfileManagement.parse(null), ProfileManagement.all);
    expect(ProfileManagement.parse('nonsense'), ProfileManagement.all);
  });

  test('mayManage: none nobody, own only the signed-in profile, all everyone', () {
    expect(ProfileManagement.none.mayManage(me, 'me'), isFalse);
    expect(ProfileManagement.own.mayManage(me, 'me'), isTrue);
    expect(ProfileManagement.own.mayManage(other, 'me'), isFalse);
    expect(ProfileManagement.all.mayManage(other, 'me'), isTrue);
    expect(ProfileManagement.none.mayManageOwn, isFalse);
    expect(ProfileManagement.own.mayManageOwn, isTrue);
  });

  test('of: reads the synced setting for the signed-in profile, all by default', () async {
    resetSharedPreferencesForTest();
    SettingsService.resetForTesting();
    final settings = await SettingsService.getInstance();
    expect(ProfileManagement.of('me'), ProfileManagement.all);
    await settings.write(SettingsService.profileManagementForProfile('me'), 'own');
    expect(ProfileManagement.of('me'), ProfileManagement.own);
    expect(ProfileManagement.of('someone-else'), ProfileManagement.all);
  });
}
