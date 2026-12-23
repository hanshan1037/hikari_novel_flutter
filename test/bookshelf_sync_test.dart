import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hikari_novel_flutter/common/database/database.dart';
import 'package:hikari_novel_flutter/models/resource.dart' as resource;
import 'package:hikari_novel_flutter/pages/bookshelf/controller.dart';
import 'package:hikari_novel_flutter/parser/parser.dart';
import 'package:hikari_novel_flutter/service/api_service.dart';
import 'package:hikari_novel_flutter/service/db_service.dart';

const emptyShelf = '<div id="content"><div class="gridtop">我的書架</div><table><tr><td colspan="5">尚無收藏</td></tr></table></div>';
const populatedShelf = '''
<div id="content"><table>
  <tr><th>选择</th><th>书名</th></tr>
  <tr><td colspan="6">提示</td></tr>
  <tr><td><input></td><td><a>缺少链接</a></td></tr>
  <tr><td><input value="17"></td><td><a href="readbookcase.php?bid=17&amp;aid=12345">第一本</a></td></tr>
  <tr><td></td><td><a href="/modules/article/readbookcase.php?aid=88&amp;bid=18">第二本</a></td></tr>
  <tr><td class="foot"></td></tr>
</table></div>''';

class _ShelfApi extends ApiService {
  final pages = <int, resource.Resource>{};
  final requested = <int>[];

  @override
  Future<resource.Resource> getBookshelf({required int classId}) async {
    requested.add(classId);
    return pages[classId] ?? const resource.Success(emptyShelf);
  }
}

class _ShelfDatabase extends Fake implements AppDatabase {
  final calls = <String>[];
  final inserted = <BookshelfEntityData>[];

  @override
  Future<T> transaction<T>(Future<T> Function() action, {bool requireNew = false}) async {
    calls.add('begin');
    final result = await action();
    calls.add('end');
    return result;
  }

  @override
  Future<void> deleteAllBookshelf() async => calls.add('deleteAll');

  @override
  Future<void> deleteDefaultBookshelf() async => calls.add('deleteDefault');

  @override
  Future<void> insertAllBookshelf(Iterable<BookshelfEntityData> data) async {
    calls.add('insert');
    inserted.addAll(data);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('书架跳过表头、合并列和无效行，按参数名获取书号和收藏编号', () {
    final books = Parser.getBookshelf(populatedShelf, 2).list;
    expect(books.map((b) => b.aid), ['12345', '88']);
    expect(books.map((b) => b.bid), ['17', '18']);
    expect(books.first.img, endsWith('/12/12345/12345s.jpg'));
    expect(books.last.img, endsWith('/0/88/88s.jpg'));
    expect(Parser.getBookshelf(emptyShelf, 1).list, isEmpty);
  });

  test('登录页、错误页和损坏的书架不能当作空书架', () {
    for (final html in [
      '<title>403 Forbidden</title>',
      '<div id="content"><form name="frmlogin"></form></div>',
      '<div id="content"><div class="blocktitle">出现错误！</div></div>',
      '<div id="content"><form action="bookcase.php"><input name="checkid[]" value="123"></form></div>',
    ]) {
      expect(() => Parser.getBookshelf(html, 0), throwsFormatException);
    }
  });

  group('同步书架', () {
    late _ShelfApi api;
    late _ShelfDatabase db;

    setUp(() {
      api = _ShelfApi();
      db = _ShelfDatabase();
      Get.put<ApiService>(api);
      Get.put(DBService()..init(db));
    });

    tearDown(() => Get.reset());

    test('六页成功后才在同一事务内替换书架', () async {
      api.pages[3] = const resource.Success(populatedShelf);
      await DBService.instance.syncBookshelves();
      expect(api.requested, [0, 1, 2, 3, 4, 5]);
      expect(db.calls, ['begin', 'deleteAll', 'insert', 'end']);
      expect(db.inserted.map((book) => book.classId), ['3', '3']);
    });

    test('任一页无法解析或网络出错时保留原书架，手动同步提示失败', () async {
      api.pages[0] = const resource.Success(populatedShelf);
      api.pages[4] = const resource.Success('<div id="content">请重新登录</div>');
      await expectLater(DBService.instance.syncBookshelves(), throwsFormatException);
      api.pages[4] = const resource.Error('请求失败');
      expect(await BookshelfController().refreshBookshelf(), 'update_failed'.tr);
      expect(db.calls, isEmpty);
    });

    test('仅刷新默认书架时保留其他分类', () async {
      await DBService.instance.syncBookshelves(defaultOnly: true);
      expect(api.requested, [0]);
      expect(db.calls, ['begin', 'deleteDefault', 'end']);
    });
  });
}
