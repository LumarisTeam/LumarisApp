/// 在线用例的参数，来自仅在运行时生成的 `.patrol.env`。
///
/// 任何失败信息都只能包含变量名，不能包含变量值。
abstract final class E2eConfig {
  static const school = String.fromEnvironment('E2E_SCHOOL');
  static const username = String.fromEnvironment('E2E_USERNAME');
  static const secret = String.fromEnvironment('E2E_PASSWORD');

  /// 已人工核对的教务服务地址；登录地址来自远程配置，提交前必须比对。
  static const website = 'https://xauatapi.xauat.site/v1';

  static List<String> get missing => [
    if (school.isEmpty) 'E2E_SCHOOL',
    if (username.isEmpty) 'E2E_USERNAME',
    if (secret.isEmpty) 'E2E_PASSWORD',
  ];
}
