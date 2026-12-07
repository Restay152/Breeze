/// 构建时覆盖更新仓库，个人 APK 不接收官方 APK 更新。
const appUpdateRepository = String.fromEnvironment(
  'BREEZE_UPDATE_REPOSITORY',
  defaultValue: 'breeze-project-org/Breeze',
);
const isPersonalUpdateChannel =
    appUpdateRepository != 'breeze-project-org/Breeze';

/// 比较上游三段版本号及个人构建的 -soutu.N 后缀。
int compareAppVersions(String left, String right) {
  List<int> parts(String value) {
    final match = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)(?:-soutu\.(\d+))?(?:\+\d+)?$')
        .firstMatch(value);
    if (match == null) throw FormatException('无效的版本号：$value');
    return [for (var i = 1; i <= 4; i++) int.parse(match[i] ?? '0')];
  }

  final a = parts(left), b = parts(right);
  for (var i = 0; i < a.length; i++) {
    final delta = a[i].compareTo(b[i]);
    if (delta != 0) return delta;
  }
  return 0;
}
