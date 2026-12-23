import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hikari_novel_flutter/models/custom_exception.dart';
import 'package:hikari_novel_flutter/models/resource.dart' as resource;
import 'package:hikari_novel_flutter/models/user_info.dart';
import 'package:hikari_novel_flutter/pages/login/session.dart';
import 'package:hikari_novel_flutter/parser/parser.dart';
import 'package:hikari_novel_flutter/service/api_service.dart';
import 'package:hikari_novel_flutter/service/db_service.dart';
import 'package:hikari_novel_flutter/service/local_storage_service.dart';

const profileHtml = '''
<div id="content"><table>
  <tr><td>用户 ID：</td><td>1203</td><td rowspan="3">没有头像</td></tr>
  <tr><td>用户名</td><td>reader</td></tr>
  <tr><td>昵称</td><td>小书虫</td></tr>
  <tr><td>注册时间</td><td>2025-06-08</td></tr>
  <tr><td>Email</td><td>reader@example.org</td></tr>
</table></div>
''';

class _Api extends ApiService {
  String? active;
  resource.Resource response = const resource.Success(profileHtml);

  @override
  Future<void> initCookie([String? cookie]) async {
    await Future<void>.delayed(Duration.zero);
    active = cookie;
  }

  @override
  Future<void> deleteCookie() async => active = null;

  @override
  Future<resource.Resource> getUserInfo() async {
    expect(active, 'jieqiUserInfo=sample');
    return response;
  }
}

class _Storage extends LocalStorageService {
  String? saved;
  UserInfo? profile;

  @override
  Future<void> setUserInfo(UserInfo value) async => profile = value;

  @override
  UserInfo? getUserInfo() => profile;

  @override
  Future<void> setCookie(String? value) async => saved = value;
}

class _Shelves extends DBService {
  bool cleared = false;
  bool fail = false;
  int syncs = 0;

  @override
  Future<void> deleteAllBookshelf() async => cleared = true;

  @override
  Future<void> syncBookshelves({bool defaultOnly = false}) async {
    syncs++;
    if (fail) throw const FormatException('无效的书架页');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('用户资料允许缺失头像、纯文本邮箱和精简后的表格', () {
    final info = Parser.getUserInfo(profileHtml);
    expect(info.uid, '1203');
    expect(info.username, '小书虫');
    expect(info.avatar, isEmpty);
    expect(info.email, 'reader@example.org');
    expect(info.registerDate, '2025-06-08');
    expect(info.point, isEmpty);
  });

  test('支持繁体字段、无 content 容器、乱序资料和邮箱链接', () {
    const html = '''
      <table><tr><td>导航</td></tr></table>
      <table>
        <tr><th>電子郵件</th><td><a href="mailto:a@example.org">a@example.org</a></td></tr>
        <tr><td>用戶名</td><td>sample</td></tr>
        <tr><td>用戶ID</td><td>108</td><td><img src="//img.wenku8.com/avatar/108.jpg"></td></tr>
        <tr><td>現有積分</td><td>56</td></tr>
      </table>''';
    final profile = Parser.getUserInfo(html);
    expect(profile.username, 'sample');
    expect(profile.uid, '108');
    expect(profile.point, '56');
    expect(profile.avatar, 'https://img.wenku8.com/avatar/108.jpg');
    expect(profile.email, 'a@example.org');
  });

  test('旧版资料表缺少图片地址或邮箱链接也能打开', () {
    final rows = List.generate(20, (i) => '<tr><td>字段$i</td><td>${i + 1}</td><td><img></td></tr>');
    rows[0] = '<tr><td>用户编号</td><td>1</td><td><img></td></tr>';
    final info = Parser.getUserInfo('<div id="content"><table>${rows.join()}</table></div>');
    expect(info.uid, '1');
    expect(info.username, '3');
    expect(info.avatar, isEmpty);
    expect(info.email, '8');
    expect(info.maxRecommendNum, '20');
  });

  test('过期登录、提示页和缺少身份字段的页面不会误判登录成功', () {
    for (final html in [
      '',
      '<title>403 Forbidden</title>',
      '<div id="content"><form name="frmlogin"><input type="password"></form></div>',
      '<div id="content"><div class="blockcontent">您还没有登录</div></div>',
      '<div id="content"><table><tr><td>UID</td><td>42</td></tr></table></div>',
      '<table><tr><td>用户名</td><td>reader</td></tr></table>',
      '<table>${List.filled(20, "<tr><td>排名</td><td>1</td></tr>").join()}</table>',
    ]) {
      expect(() => Parser.getUserInfo(html), throwsFormatException);
    }
  });

  test('仅从文库的 HTTPS 页面接收准确匹配的登录 Cookie', () {
    expect(LoginSession.isWenkuPage(Uri.parse('https://www.wenku8.cc/index.php')), isTrue);
    expect(LoginSession.isWenkuPage(Uri.parse('https://wenku8.net/')), isTrue);
    expect(LoginSession.isWenkuPage(Uri.parse('https://example.org/?site=wenku8.cc')), isFalse);
    expect(LoginSession.isWenkuPage(Uri.parse('https://www.wenku8.cc.example.org/')), isFalse);
    expect(LoginSession.isWenkuPage(Uri.parse('http://www.wenku8.cc/')), isFalse);
    expect(LoginSession.cookieFrom({'jieqiUserInfoBackup': 'old', 'jieqiVisitInfo': 'visit'}), isNull);
    expect(LoginSession.cookieFrom({'jieqiUserInfo': null}), isNull);
    expect(LoginSession.cookieFrom({'jieqiUserInfo': 'abc%3D%2C='}), 'jieqiUserInfo=abc%3D%2C=');
    final cookie = LoginSession.cookieFrom({'jieqiUserInfo': 'a,b; c', 'jieqiVisitInfo': 'x%26y'});
    expect(cookie, 'jieqiUserInfo=a%2Cb%3B%20c;jieqiVisitInfo=x%26y');
    expect(() => Cookie.fromSetCookieValue(cookie!.split(';').first), returnsNormally);
  });

  group('登录后返回 App', () {
    late _Api api;
    late _Storage storage;
    late _Shelves shelves;

    setUp(() {
      api = _Api();
      storage = _Storage();
      shelves = _Shelves();
      Get.put<ApiService>(api);
      Get.put<LocalStorageService>(storage);
      Get.put<DBService>(shelves);
    });
    tearDown(() => Get.reset());

    test('验证身份后才保存会话，之后同步一次书架', () async {
      expect(await LoginSession.signIn('jieqiUserInfo=sample'), isTrue);
      expect(storage.saved, 'jieqiUserInfo=sample');
      expect(storage.profile?.uid, '1203');
      expect(shelves.syncs, 1);
    });

    test('错误页不会保存会话或删除已有书架', () async {
      api.response = const resource.Success('<div id="content">登录状态失效</div>');
      await expectLater(LoginSession.signIn('jieqiUserInfo=sample'), throwsFormatException);
      expect(api.active, isNull);
      expect(storage.saved, isNull);
      expect(shelves.cleared, isFalse);
      expect(shelves.syncs, 0);
    });

    test('站点拒绝访问时保留明确的错误类型', () async {
      api.response = const resource.Error(cloudflare403ExceptionMessage);
      await expectLater(LoginSession.signIn('jieqiUserInfo=sample'), throwsA(isA<FormatException>().having((e) => e.message, '原因', cloudflare403ExceptionMessage)));
      expect(storage.saved, isNull);
    });

    test('同账号书架失败时保留登录及原书架，切换账号不沿用缓存', () async {
      shelves.fail = true;
      storage.profile = Parser.getUserInfo(profileHtml);
      expect(await LoginSession.signIn('jieqiUserInfo=sample'), isFalse);
      expect(storage.saved, 'jieqiUserInfo=sample');
      expect(api.active, isNotNull);
      expect(shelves.cleared, isFalse);

      api.response = resource.Success(profileHtml.replaceFirst('1203', '9000'));
      expect(await LoginSession.signIn('jieqiUserInfo=sample'), isFalse);
      expect(shelves.cleared, isTrue);
      expect(storage.profile?.uid, '9000');
    });
  });
}
