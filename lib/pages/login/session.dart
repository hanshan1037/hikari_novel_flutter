import 'package:get/get.dart';

import '../../models/common/wenku8_node.dart';
import '../../models/custom_exception.dart';
import '../../models/resource.dart';
import '../../parser/parser.dart';
import '../../service/api_service.dart';
import '../../service/db_service.dart';
import '../../service/local_storage_service.dart';

class LoginSession {
  static bool isWenkuPage(Uri uri) {
    if (uri.scheme != 'https' || uri.userInfo.isNotEmpty || uri.port != 443) return false;
    return Wenku8Node.values.any((node) {
      final host = Uri.parse(node.node).host;
      return uri.host == host || uri.host == host.replaceFirst('www.', '');
    });
  }

  static String? cookieFrom(Map<String, String?> cookies) {
    // 保留已编码的内容，只转义不允许出现在 Cookie 值里的字符。
    String encode(String? value) => (value ?? '').replaceAllMapped(
      RegExp(r'[^\x21\x23-\x2b\x2d-\x3a\x3c-\x5b\x5d-\x7e]', unicode: true),
      (match) => Uri.encodeComponent(match[0] ?? ''),
    );

    final user = encode(cookies['jieqiUserInfo']?.trim());
    if (user.isEmpty) return null;
    final visit = encode(cookies['jieqiVisitInfo']?.trim());
    return 'jieqiUserInfo=$user${visit.isEmpty ? '' : ';jieqiVisitInfo=$visit'}';
  }

  // 只有站点返回有效的账号资料后才持久化本次登录。书架可以单独重试。
  static Future<bool> signIn(String cookie) async {
    final api = ApiService.instance;
    final storage = LocalStorageService.instance;
    final db = DBService.instance;
    try {
      await api.initCookie(cookie);
      final result = await api.getUserInfo().timeout(const Duration(seconds: 30), onTimeout: () => const Error());
      if (result is Error) {
        final message = result.error.toString();
        if (message.contains(cloudflareChallengeExceptionMessage)) throw const FormatException(cloudflareChallengeExceptionMessage);
        if (message.contains(cloudflare403ExceptionMessage)) throw const FormatException(cloudflare403ExceptionMessage);
        throw FormatException('network_error'.tr);
      }
      final profile = Parser.getUserInfo(result.data);
      if (storage.getUserInfo()?.uid != profile.uid) {
        // 不同账号不能共用书架缓存。
        await db.deleteAllBookshelf();
      }
      await storage.setUserInfo(profile);
      await storage.setCookie(cookie);
    } catch (_) {
      await api.deleteCookie();
      rethrow;
    }

    try {
      await db.syncBookshelves();
      return true;
    } catch (_) {
      return false;
    }
  }
}
