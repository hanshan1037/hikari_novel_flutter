import 'package:get/get.dart';

import '../common/database/database.dart';
import '../parser/parser.dart';
import 'api_service.dart';

class DBService extends GetxService {
  static DBService get instance => Get.find<DBService>();

  late final AppDatabase _db;

  void init([AppDatabase? database]) {
    _db = database ?? AppDatabase();
  }

  Future<void> deleteAllBookshelf() => _db.deleteAllBookshelf();

  Future<void> syncBookshelves({bool defaultOnly = false}) async {
    // 全部页面都通过校验后再替换缓存，避免一页失败就丢失整个书架。
    final shelves = await Future.wait(
      List.generate(defaultOnly ? 1 : 6, (index) async {
        final result = await ApiService.instance.getBookshelf(classId: index).timeout(const Duration(seconds: 30));
        final html = result.data;
        if (html is! String) throw StateError('书架请求失败');
        return Parser.getBookshelf(html, index);
      }),
    );

    final entries = [
      for (final shelf in shelves)
        for (final book in shelf.list)
          BookshelfEntityData(aid: book.aid, bid: book.bid, url: book.url, title: book.title, img: book.img, classId: shelf.classId),
    ];
    await _db.transaction(() async {
      if (defaultOnly) {
        await _db.deleteDefaultBookshelf();
      } else {
        await _db.deleteAllBookshelf();
      }
      if (entries.isNotEmpty) await _db.insertAllBookshelf(entries);
    });
  }

  Stream<List<BookshelfEntityData>> getBookshelfByClassId(String classId) => _db.getBookshelfByClassId(classId);

  Future<List<BookshelfEntityData>> getAllBookshelf() => _db.getAllBookshelf();

  Future<List<BookshelfEntityData>> getBookshelfByKeyword(String keyword) => _db.getBookshelfByKeyword(keyword);

  Future<void> upsertBrowsingHistory(BrowsingHistoryEntityData data) => _db.upsertBrowsingHistory(data);

  Stream<List<BrowsingHistoryEntityData>> getWatchableAllBrowsingHistory() => _db.getWatchableAllBrowsingHistory();

  Future<void> deleteBrowsingHistory(String aid) => _db.deleteBrowsingHistory(aid);

  Future<void> deleteAllBrowsingHistory() => _db.deleteAllBrowsingHistory();

  Future<void> upsertSearchHistory(SearchHistoryEntityData data) => _db.upsertSearchHistory(data);

  Stream<List<SearchHistoryEntityData>> getAllSearchHistory() => _db.getAllSearchHistory();

  Future<void> deleteAllSearchHistory() => _db.deleteAllSearchHistory();

  Future<void> upsertReadHistory(ReadHistoryEntityData data) => _db.upsertReadHistory(data);

  Future<ReadHistoryEntityData?> getReadHistoryByCid(String cid) => _db.getReadHistoryByCid(cid);

  Stream<ReadHistoryEntityData?> getLastestReadHistoryByAid(String aid) => _db.getLastestReadHistoryByAid(aid);

  Stream<ReadHistoryEntityData?> getWatchableReadHistoryByCid(String cid) => _db.getWatchableReadHistoryByCid(cid);

  Stream<List<ReadHistoryEntityData>> getWatchableReadHistoryByVolume(List<String> cids) => _db.getWatchableReadHistoryByVolume(cids);

  Future<void> deleteReadHistoryByCid(String cid) => _db.deleteReadHistoryByCid(cid);

  Future<void> upsertReadHistoryDirectly(ReadHistoryEntityData data) => _db.upsertReadHistoryDirectly(data);

  Future<void> deleteAllReadHistory() => _db.deleteAllReadHistory();

  Future<void> upsertNovelDetail(NovelDetailEntityData data) => _db.upsertNovelDetail(data);

  Future<NovelDetailEntityData?> getNovelDetail(String aid) => _db.getNovelDetail(aid);

  Future<void> deleteAllNovelDetail() => _db.deleteAllNovelDetail();
}
