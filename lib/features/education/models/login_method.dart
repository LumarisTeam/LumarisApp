/// 当前会话的获取方式。
///
/// 密码会话沿用现有的静默重登；WebView 会话没有密码，401 时只能提示用户
/// 回到登录页重新完成学校认证。
enum LoginMethod {
  password(0),
  webview(1);

  const LoginMethod(this.value);

  /// 写入 `PrefsKeys.LOGIN_METHOD` 的值。
  final int value;

  /// 未知/缺失值按密码会话处理，兼容升级前的旧登录态。
  static LoginMethod fromValue(int? value) => value == LoginMethod.webview.value
      ? LoginMethod.webview
      : LoginMethod.password;
}
