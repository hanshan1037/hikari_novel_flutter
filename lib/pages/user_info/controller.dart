import 'package:get/get.dart';
import 'package:hikari_novel_flutter/models/resource.dart';
import 'package:hikari_novel_flutter/models/user_info.dart';
import 'package:hikari_novel_flutter/parser/parser.dart';

import '../../models/page_state.dart';
import '../../service/api_service.dart';
import '../../service/local_storage_service.dart';

class UserInfoController extends GetxController {
  Rx<PageState> pageState = Rx(PageState.loading);
  String errorMsg = "";
  Rxn<UserInfo> userInfo = Rxn();

  @override
  void onReady() {
    super.onReady();

    userInfo.value = LocalStorageService.instance.getUserInfo();
    if (userInfo.value == null) {
      getPage();
    } else {
      pageState.value = PageState.success;
    }
  }

  void getPage() async {
    pageState.value = PageState.loading;
    final data = await ApiService.instance.getUserInfo();
    switch (data) {
      case Success():
        {
          try {
            final info = Parser.getUserInfo(data.data);
            await LocalStorageService.instance.setUserInfo(info);
            userInfo.value = info;
            pageState.value = PageState.success;
          } on FormatException catch (e) {
            errorMsg = e.message;
            pageState.value = PageState.error;
          }
        }
      case Error():
        {
          errorMsg = data.error;
          pageState.value = PageState.error;
        }
    }
  }
}
