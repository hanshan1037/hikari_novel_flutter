import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:get/get.dart';
import 'package:hikari_novel_flutter/main.dart';
import 'package:hikari_novel_flutter/models/page_state.dart';
import 'package:hikari_novel_flutter/widgets/state_page.dart';

import '../../router/route_path.dart';
import 'controller.dart';

class LoginPage extends StatelessWidget {
  LoginPage({super.key});

  final controller = Get.put(LoginController());

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => PopScope(
        canPop: controller.pageState.value != PageState.loading,
        child: Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            automaticallyImplyLeading: false,
            leading: controller.pageState.value == PageState.loading ? null : CloseButton(onPressed: Get.back),
            title: Obx(() => Text(controller.currentUrl.value)),
            actions: controller.pageState.value == PageState.success
                ? [
                    IconButton(
                      onPressed: () async {
                        if (await controller.inAppWebViewController?.canGoBack() == true) {
                          controller.inAppWebViewController?.goBack();
                        }
                      },
                      icon: Icon(Icons.arrow_upward),
                      tooltip: "back_to_previous_web_page".tr,
                    ),
                    IconButton(onPressed: () => controller.inAppWebViewController?.reload(), icon: Icon(Icons.refresh), tooltip: "refresh_web_page".tr),
                  ]
                : [],
          ),
          body: switch (controller.pageState.value) {
            PageState.error => ErrorMessage(msg: controller.errorMsg, action: () => Get.offAllNamed(RoutePath.welcome), buttonText: "re_login".tr),
            PageState.success => _webView(),
            _ => const LoadingPage(),
          },
        ),
      ),
    );
  }

  Widget _webView() {
    return Column(
      children: [
        Obx(
          () => AnimatedContainer(
            curve: Curves.easeInOut,
            duration: const Duration(milliseconds: 350),
            height: controller.showLoading.value ? 4 : 0,
            child: LinearProgressIndicator(value: controller.loadingProgress.value / 100),
          ),
        ),
        Expanded(
          child: SafeArea(
            child: InAppWebView(
              key: controller.webViewKey,
              webViewEnvironment: webViewEnvironment,
              initialUrlRequest: URLRequest(url: WebUri(controller.url)),
              initialSettings: controller.settings,
              onWebViewCreated: (webController) => controller.inAppWebViewController = webController,
              onLoadStart: (_, webUri) => controller.currentUrl.value = webUri?.toString() ?? '',
              onLoadStop: (webController, webUri) async {
                if (webUri == null) return;
                if (webUri.toString() == controller.url) {
                  // 移除仅在浏览器进程内有效的登录选项。
                  await webController.evaluateJavascript(
                    source: """document.querySelector('select[name="usecookie"] option[value="0"]')?.remove();""",
                  );
                }
                await controller.saveCookie(webUri);
              },
              onProgressChanged: (_, progress) {
                controller.showLoading.value = progress != 100;
                controller.loadingProgress.value = progress;
              },
            ),
          ),
        ),
      ],
    );
  }
}
