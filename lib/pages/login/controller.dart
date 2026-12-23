import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:get/get.dart';
import 'package:hikari_novel_flutter/main.dart';
import 'package:hikari_novel_flutter/models/common/wenku8_node.dart';
import 'package:hikari_novel_flutter/models/page_state.dart';
import 'package:hikari_novel_flutter/common/constants.dart';
import 'package:hikari_novel_flutter/router/route_path.dart';
import 'package:hikari_novel_flutter/service/api_service.dart';

import '../../widgets/state_page.dart';
import 'session.dart';

class LoginController extends GetxController {
  RxBool showLoading = true.obs;
  RxInt loadingProgress = 0.obs;
  final CookieManager cookieManager = CookieManager.instance(webViewEnvironment: webViewEnvironment);
  InAppWebViewController? inAppWebViewController;
  final GlobalKey webViewKey = GlobalKey();
  final InAppWebViewSettings settings = InAppWebViewSettings(isInspectable: kDebugMode, userAgent: kUserAgent["User-Agent"], javaScriptEnabled: true);
  RxString currentUrl = "".obs;

  final pageState = PageState.loading.obs;
  String errorMsg = "";

  String get url => "${ApiService.instance.wenku8Node.node}/login.php";

  @override
  void onInit() {
    super.onInit();
    _prepareLogin();
  }

  Future<void> _prepareLogin() async {
    try {
      await cookieManager.deleteAllCookies().timeout(const Duration(seconds: 10));
      if (!isClosed) pageState.value = PageState.success;
    } catch (_) {
      _showError('login_failed'.tr);
    }
  }

  void _showError(String message) {
    if (isClosed) return;
    errorMsg = message;
    pageState.value = PageState.error;
  }

  Future<void> saveCookie(WebUri uri) async {
    showLoading.value = false;
    if (isClosed || pageState.value != PageState.success || !LoginSession.isWenkuPage(uri)) return;

    try {
      final cookies = await cookieManager.getCookies(url: uri);
      // 登录和随后的网页跳转可能连续触发 onLoadStop。
      if (isClosed || pageState.value != PageState.success) return;
      final cookie = LoginSession.cookieFrom({for (final item in cookies) item.name: item.value?.toString()});
      if (cookie == null) return;

      pageState.value = PageState.loading;
      final synced = await LoginSession.signIn(cookie);
      if (isClosed) return;
      Get.offAllNamed(RoutePath.main);
      if (!synced) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final context = Get.context;
          if (context != null && context.mounted) showSnackBar(message: 'login_shelf_failed'.tr, context: context);
        });
      }
    } on FormatException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('login_failed'.tr);
    }
  }
}
