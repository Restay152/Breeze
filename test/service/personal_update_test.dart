import 'package:flutter_test/flutter_test.dart';
import 'package:zephyr/service/update/personal_update.dart';

void main() {
  test('个人构建编号可连续升级，并跟随上游稳定版升级', () {
    expect(
      compareAppVersions('v3.1.3-soutu.2', '3.1.3-soutu.1'),
      greaterThan(0),
    );
    expect(
      compareAppVersions('v3.1.4-soutu.1', '3.1.3-soutu.99'),
      greaterThan(0),
    );
    expect(compareAppVersions('v3.1.3-soutu.2', '3.1.3-soutu.2'), 0);
    expect(compareAppVersions('v3.1.3', '3.1.2'), greaterThan(0));
    expect(() => compareAppVersions('invalid', '3.1.3'), throwsFormatException);
  });
}
