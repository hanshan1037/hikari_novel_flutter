import 'package:get/get.dart';
import 'package:hikari_novel_flutter/models/common/wenku8_node.dart';
import 'package:hikari_novel_flutter/models/novel_detail.dart';
import 'package:hikari_novel_flutter/models/recommend_block.dart';
import 'package:hikari_novel_flutter/models/reply_item.dart';
import 'package:hikari_novel_flutter/service/api_service.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart';

import '../common/image_url_helper.dart';

import '../common/log.dart';
import '../common/util.dart';
import '../models/bookshelf.dart';
import '../models/cat_chapter.dart';
import '../models/cat_volume.dart';
import '../models/comment_item.dart';
import '../models/content.dart';
import '../models/novel_cover.dart';
import '../models/user_info.dart';

///此部分的代码基本都是沿用之前的逻辑，然后用AI转化了下
class Parser {
  static List<NovelCover> parseToList(String htmlContent) {
    final node = ApiService.instance.wenku8Node.node.replaceAll("https://", "");
    final List<NovelCover> result = [];
    final Document document = parse(htmlContent);

    final Element? contentElement = document.getElementById("content");
    if (contentElement == null) {
      return result;
    }
    const String targetStyle = "width:373px;height:136px;float:left;margin:5px 0px 5px 5px;";
    final List<Element> bookItems = contentElement.querySelectorAll('[style="$targetStyle"]');

    for (final Element novelItem in bookItems) {
      try {
        final Element? imgElement = novelItem.querySelector("img");
        final String rawImg = imgElement?.attributes['src'] ?? '';
        String img = rawImg;

        final Element? titleLinkElement = novelItem.querySelector("a");
        final String title = titleLinkElement?.attributes['title'] ?? "";

        final Element? divElement = novelItem.querySelector("div");
        final Element? detailLinkElement = divElement?.querySelector("a");
        final String href = detailLinkElement?.attributes['href'] ?? '';
        final String detailUrl = (href.isNotEmpty) ? "https://$node$href" : '';

        if (detailUrl.isEmpty) {
          continue;
        }

        if (rawImg == "/images/noimg.jpg" || img.isEmpty) {
          img = "https://$node/modules/article/images/nocover.jpg";
        } else {
          img = ImageUrlHelper.normalize(img);
        }

        String aid = "";

        final bookIndex = detailUrl.indexOf("book/");
        final htmIndex = detailUrl.indexOf(".htm");
        if (bookIndex != -1 && htmIndex != -1 && htmIndex > bookIndex + 5) {
          aid = detailUrl.substring(bookIndex + 5, htmIndex);
        } else {
          final aidIndex = detailUrl.indexOf("aid=");
          final bidIndex = detailUrl.indexOf("&bid=");
          if (aidIndex != -1 && bidIndex != -1 && bidIndex > aidIndex + 4) {
            aid = detailUrl.substring(aidIndex + 4, bidIndex);
          }
        }

        if (title != "" && detailUrl.isNotEmpty) {
          result.add(NovelCover(title, img, aid));
        }
      } catch (e, stackTrace) {
        Log.e(stackTrace);
      }
    }

    return result;
  }

  static List<NovelCover> parseOtherBookshelfToList(String html) {
    final List<NovelCover> list = [];
    final Document document = parse(html);
    final Element? content = document.getElementById('centerm');
    if (content != null) {
      final List<Element> trElements = content.getElementsByTagName('tr');
      for (int index = 1; index < trElements.length; index++) {
        final Element element = trElements[index];
        final List<Element> anchorElements = element.getElementsByTagName('a');
        if (anchorElements.length >= 2) {
          final String title = anchorElements[0].text.trim();
          final String href = anchorElements[1].attributes['href'] ?? '';
          final String aid = Uri.parse(href).queryParameters['bid'] ?? '';
          list.add(NovelCover(title, null, aid));
        }
      }
    }
    return list;
  }

  static NovelDetail getNovelDetail(String html) {
    bool isOffShelves = false;
    final Document document = parse(html);
    final Element? t1 = document.getElementById('content');
    final Element t2 = t1!.getElementsByTagName('table')[0];
    final String title = t2.querySelector('span > b')?.text.trim() ?? '';
    final trs = t2.getElementsByTagName('tr');
    final tds = trs[2].getElementsByTagName('td');
    final String author = tds[1].text.trim().substring(5);
    final String status = tds[2].text.trim().substring(5);
    String finUpdate;
    try {
      finUpdate = tds[3].text.trim().substring(5) + "update".tr;
    } catch (_) {
      isOffShelves = true;
      finUpdate = "delisted".tr;
    }
    String imgUrl = t1.getElementsByTagName('img')[0].attributes['src'] ?? '';
    imgUrl = ImageUrlHelper.normalize(imgUrl);
    final table2 = t1.getElementsByTagName('table')[2];
    final td2 = table2.getElementsByTagName('td')[1];
    final spans = td2.getElementsByTagName('span');
    String introduce = "";
    try {
      introduce = spans[5].innerHtml.replaceAll("<br>", "\n");
    } catch (_) {}
    final String tag = spans[0].text;
    String tempHeat = spans[1].text;
    bool isAnimated = false;
    try {
      table2.getElementsByTagName('td')[0].getElementsByTagName('span')[0].text;
      isAnimated = true;
    } catch (_) {
      isAnimated = false;
    }

    String trending;
    String heat;
    if (isOffShelves) {
      //书籍下架
      introduce = tempHeat;
      heat = "not_trending".tr;
      trending = "not_trending".tr;
    } else {
      final rawDate = finUpdate.split("update".tr)[0];
      finUpdate = Util.getDateTime(rawDate) + "update".tr;
      finUpdate = finUpdate.trim();

      try {
        trending = "increase_rate".tr + tempHeat.substring(18, 20);
      } catch (_) {
        trending = "increase_rate".tr + tempHeat.substring(18, 19);
      }

      heat = "heat".tr + tempHeat.substring(5, 7);
    }

    final tags = tag.replaceRange(0, 7, "").split(" ");

    return NovelDetail(title, author, status, finUpdate, imgUrl, introduce, tags, heat, trending, isAnimated);
  }

  static int getMaxNum(String html) {
    final document = parse(html);
    final List<Element> lastPageElements = document.getElementsByClassName("last");
    int pageCount = 0;
    for (final tempElement in lastPageElements) {
      final String textContent = tempElement.text.trim();
      final int? parsedPage = int.tryParse(textContent);
      if (parsedPage != null) {
        pageCount = parsedPage;
      }
    }
    return pageCount;
  }

  static List<RecommendBlock> getRecommend(String html) {
    Document document = parse(html);
    Element? a = document.getElementById("centers");
    List<RecommendBlock> recommendBlockList = [];
    for (int i = 1; i <= 3; i++) {
      List<NovelCover> blockList = [];
      Element? block = a?.getElementsByClassName("block")[i];
      if (block == null) continue;
      String blockTitle = block.getElementsByClassName("blocktitle")[0].text;
      if (i == 1) {
        blockTitle = blockTitle.split("(")[0];
      }
      List<Element> tempBlock1Content = block.querySelectorAll("div[style='float: left;text-align:center;width: 95px; height:155px;overflow:hidden;']");
      for (var j in tempBlock1Content) {
        String title = j.getElementsByTagName("a")[1].text;
        String img = ImageUrlHelper.normalize(j.getElementsByTagName("img")[0].attributes["src"] ?? "");
        String url = j.getElementsByTagName("a")[0].attributes["href"] ?? "";
        String aid = url.contains("book/") ? url.substring(url.indexOf("book/") + 5, url.indexOf(".htm")) : "";
        blockList.add(NovelCover(title, img, aid));
      }
      recommendBlockList.add(RecommendBlock(blockTitle, blockList));
    }
    for (int i = 2; i <= 3; i++) {
      Element? b = document.querySelectorAll("div.main")[i];
      List<NovelCover> blockList = [];
      String blockTitle = b.querySelector("div.blocktitle")?.text ?? "";
      if (i == 3) {
        blockTitle = blockTitle.split("(")[0];
      }
      List<Element> tempBlock1Content = b.querySelectorAll("div[style='float: left;text-align:center;width: 95px; height:155px;overflow:hidden;']");
      for (var j in tempBlock1Content) {
        try {
          String title = j.getElementsByTagName("a")[1].text;
          final String img = ImageUrlHelper.normalize(j.getElementsByTagName("img")[0].attributes["src"] ?? "");
          String url = j.getElementsByTagName("a")[0].attributes["href"] ?? "";
          String aid = url.contains("book/") ? url.substring(url.indexOf("book/") + 5, url.indexOf(".htm")) : "";
          blockList.add(NovelCover(title, img, aid));
        } catch (e) {
          continue;
        }
      }
      recommendBlockList.add(RecommendBlock(blockTitle, blockList));
    }

    return recommendBlockList;
  }

  static List<CatVolume> getCatalogue(String html) {
    final document = parse(html);

    final table = document.querySelector('table.css');
    if (table == null) return [];

    final rows = table.querySelectorAll('tr');
    final List<CatVolume> volumes = [];

    String? currentVolumeTitle;
    List<CatChapter> currentChapters = [];

    for (var row in rows) {
      final volTd = row.querySelector('td.vcss');
      if (volTd != null) {
        if (currentVolumeTitle != null) {
          volumes.add(CatVolume(title: currentVolumeTitle, chapters: currentChapters));
          currentChapters = [];
        }
        currentVolumeTitle = volTd.text.trim();
        continue;
      }

      final ccssTds = row.querySelectorAll('td.ccss');
      for (var td in ccssTds) {
        final linkEl = td.querySelector('a');
        if (linkEl == null) continue;

        final title = linkEl.text.trim();
        final href = linkEl.attributes['href']?.trim() ?? '';

        if (title.isEmpty || href.isEmpty) continue;

        String cid = '';
        final parts = href.split('&cid=');
        if (parts.length > 1) {
          cid = parts.last;
        }

        currentChapters.add(CatChapter(title: title, cid: cid));
      }
    }

    if (currentVolumeTitle != null) {
      volumes.add(CatVolume(title: currentVolumeTitle, chapters: currentChapters));
    }

    return volumes;
  }

  static List<CommentItem> getComment(String html) {
    final document = parse(html);
    final contentEl = document.getElementById('content');
    if (contentEl == null) {
      throw StateError('Element with id "content" not found');
    }
    final tables = contentEl.getElementsByTagName('table');
    if (tables.length < 3) {
      throw StateError('Expected at least 3 tables inside "content"');
    }
    final targetTable = tables[2];
    final rows = targetTable.getElementsByTagName('tr');
    final comments = <CommentItem>[];
    for (final row in rows) {
      if (row.attributes.containsKey('align')) continue;
      final tds = row.getElementsByTagName('td');
      if (tds.length < 4) continue;
      final a0 = tds[0].querySelector('a');
      var reply = a0?.attributes['href'] ?? '';
      RegExp regExp = RegExp(r"rid=(\d+)");
      RegExpMatch? match = regExp.firstMatch(reply);
      if (match != null) {
        reply = match.group(1)!;
      }
      final contentText = a0?.text.trim() ?? '';
      final viewAndReply = tds[1].text.trim();
      final idx = viewAndReply.indexOf('/');
      final replyCount = idx > 0 ? viewAndReply.substring(0, idx) : '';
      final viewCount = (idx >= 0 && idx + 1 < viewAndReply.length) ? viewAndReply.substring(idx + 1) : '';
      final a2 = tds[2].querySelector('a');
      final userName = a2?.text.trim() ?? '';
      final href2 = a2?.attributes['href'] ?? '';
      final uid = href2.contains('uid=') ? href2.split('uid=').last : '';
      final timeRaw = tds[3].text.trim();
      final time = Util.getDateTime(timeRaw);

      comments.add(CommentItem(rid: reply, content: contentText, replyCount: replyCount, viewCount: viewCount, userName: userName, uid: uid, time: time));
    }

    return comments;
  }

  static List<ReplyItem> getReply(String html) {
    final document = parse(html);
    final Element? a = document.getElementById("content");
    if (a == null) {
      return [];
    }
    final List<Element> b = a.getElementsByTagName("table");
    final List<Element> paddingTables = a.querySelectorAll("table[cellpadding='3']");
    if (paddingTables.length > 1) {
      final Element d = paddingTables[1];
      final Element? lastElement = d.querySelector(".last");
      if (lastElement != null) {}
    }
    final List<ReplyItem> tempR = [];
    int count = 0;
    for (final Element c in b) {
      count++;
      if (count < 4) {
        continue;
      } else if (count == b.length - 1) {
        break;
      }
      final List<Element> tds = c.querySelectorAll("td");
      if (tds.length < 2) {
        continue;
      }
      final Element firstTd = tds[0];
      final Element? userLink = firstTd.querySelector("a");
      String userName = userLink?.text ?? "";
      String uid = "";
      final String? href = userLink?.attributes["href"];
      if (href != null && href.contains("uid=")) {
        final List<String> parts = href.split("uid=");
        if (parts.length > 1) {
          uid = parts[1];
        }
      }
      final Element secondTd = tds[1];
      final List<Element> divsInSecondTd = secondTd.querySelectorAll("div");
      String rawTime = "";
      if (divsInSecondTd.length > 1) {
        final Element timeDiv = divsInSecondTd[1];
        rawTime = timeDiv.text;
        if (rawTime.contains("|")) {
          final int pipeIndex = rawTime.indexOf("|");
          if (pipeIndex > 0) {
            rawTime = rawTime.substring(0, pipeIndex - 1);
          }
        }
      }
      final String time = rawTime;
      String content = "";
      if (divsInSecondTd.length > 2) {
        final Element contentDiv = divsInSecondTd[2];
        content = contentDiv.text;
      }
      final String formattedTime = Util.getDateTime(time.trim());
      tempR.add(ReplyItem(content: content, userName: userName, uid: uid, time: formattedTime));
    }
    return tempR;
  }

  static Bookshelf getBookshelf(String html, int classId) {
    final content = parse(html).getElementById('content');
    if (content == null || content.querySelector('form[name="frmlogin"], input[type="password"]') != null) {
      throw const FormatException('无法识别书架页面');
    }

    final novels = <BookshelfNovelInfo>[];
    for (final row in content.querySelectorAll('tr')) {
      final cells = row.children.where((cell) => cell.localName == 'td').toList();
      if (cells.length < 2 || cells.first.classes.contains('foot')) continue;

      final link = cells[1].querySelector('a[href]');
      final bookUrl = link?.attributes['href']?.trim() ?? '';
      final query = Uri.tryParse(bookUrl)?.queryParameters;
      final aid = query?['aid'] ?? '';
      final bid = (cells.first.querySelector('input[value]')?.attributes['value'] ?? query?['bid'] ?? '').trim();
      final title = link?.text.trim() ?? '';
      if (bid.isEmpty || title.isEmpty || !RegExp(r'^[0-9]+$').hasMatch(aid)) continue;

      final folder = aid.length <= 3 ? '0' : aid.substring(0, aid.length - 3);
      final img = 'https://img.wenku8.com/image/$folder/$aid/${aid}s.jpg';
      novels.add(BookshelfNovelInfo(bid: bid, aid: aid, url: bookUrl, title: title, img: img));
    }

    // 登录页、错误页和不完整的条目不能作为空书架写回本地。
    if (novels.isEmpty) {
      final hasEntries = content.querySelector('input[name="checkid[]"], a[href*="readbookcase.php"]') != null;
      final shelfForm = content.querySelector('form[action*="bookcase.php"], select[name="classlist"], select[name="newclassid"]');
      final heading = content.querySelector('.gridtop')?.text ?? '';
      if (hasEntries || (shelfForm == null && !RegExp('书架|書架').hasMatch(heading))) {
        throw const FormatException('无法识别书架内容');
      }
    }
    return Bookshelf(list: novels, classId: classId.toString());
  }

  static String novelVote(String html) {
    Document document = parse(html);
    var blockContent = document.getElementsByClassName("blockcontent");
    if (blockContent.isNotEmpty) {
      var targetDiv = blockContent[0].querySelector("div[style='padding:10px']");
      return targetDiv!.text;
    }
    return "";
  }

  static UserInfo getUserInfo(String html) {
    final document = parse(html);
    final root = document.getElementById('content') ?? document.body;
    if (root == null || root.querySelector('form[name="frmlogin"], input[type="password"]') != null) {
      throw FormatException('login_expired'.tr);
    }
    final error = root.querySelector('.blockcontent')?.text ?? '';
    if (RegExp(r'未登录|未登入|没有登录|沒有登錄|尚未登|请先登录|請先登').hasMatch(error)) {
      throw FormatException('login_expired'.tr);
    }

    // 站点会根据账号隐藏部分资料行，按同一张表内的字段名读取，避免错位。
    for (final table in root.querySelectorAll('table')) {
      final fields = <String, String>{};
      final values = <String>[];
      for (final row in table.querySelectorAll('tr')) {
        if (row.parent != table && row.parent?.parent != table) continue;
        final cells = row.children.where((e) => e.localName == 'td' || e.localName == 'th').toList();
        final value = cells.length >= 2 ? cells[1].text.trim() : '';
        values.add(value);
        if (cells.length < 2 || value.isEmpty) continue;
        final label = cells.first.text.replaceAll(RegExp(r'[\s:：]'), '').toLowerCase();
        fields[label] = value;
      }

      // 兼容旧版 20 行的资料表。精简版绝不按行号猜测资料。
      final legacy = values.length >= 20 &&
          RegExp(r'^[1-9]\d*$').hasMatch(values.first) &&
          fields.keys.any((label) => RegExp('用户|用戶|昵称|暱稱|會員|会员|註冊|注册|uid|email').hasMatch(label));
      String field(List<String> labels, int index) {
        for (final label in labels) {
          final value = fields[label];
          if (value != null) return value;
        }
        return legacy ? values[index] : '';
      }

      final uid = field(['用户id', '用戶id', '使用者id', '用户编号', '用戶編號', 'uid', 'id'], 0);
      final name = field(['昵称', '暱稱', '昵稱', '用户名', '用戶名', '使用者名稱', '帐号', '帳號'], 2);
      if (!RegExp(r'^[1-9]\d*$').hasMatch(uid) || name.isEmpty) continue;

      final src = table.querySelector('img[src]')?.attributes['src'] ?? '';
      final avatar = Uri.tryParse(ImageUrlHelper.normalize(src));
      return UserInfo(
        avatar: avatar != null && avatar.scheme == 'https' && avatar.host.isNotEmpty ? avatar.toString() : '',
        uid: uid,
        username: name,
        userLevel: field(['等级', '等級', '用户等级', '用戶等級', '会员等级', '會員等級'], 4),
        email: field(['email', 'e-mail', '电子邮箱', '電子郵箱', '邮箱', '郵箱', '電子郵件'], 7),
        registerDate: field(['注册日期', '註冊日期', '注册时间', '註冊時間'], 12),
        contribution: field(['贡献值', '貢獻值', '贡献', '貢獻'], 13),
        experience: field(['经验值', '經驗值', '经验', '經驗'], 14),
        point: field(['现有积分', '現有積分', '积分', '積分', '当前积分', '當前積分'], 15),
        maxBookshelfNum: field(['书架最大收藏量', '書架最大收藏量', '书架容量', '書架容量'], 18),
        maxRecommendNum: field(['每天允许推荐次数', '每天允許推薦次數', '每天推荐次数', '每天推薦次數'], 19),
      );
    }
    throw FormatException('profile_unavailable'.tr);
  }

  static bool isError(String html) {
    Document document = parse(html);

    List<Element> elements = document.getElementsByClassName('blocktitle');

    String t;
    try {
      if (elements.isEmpty) throw StateError('No .blocktitle elements found');
      t = elements.first.text;
    } catch (_) {
      return false;
    }

    return t == '出现错误！' || t == '出現錯誤！';
  }

  ///判断搜索结果是否只有一个
  static NovelCover? isSearchResultOnlyOne(String html) {
    try {
      final Document document = parse(html);
      final Element? content = document.getElementById('content');
      if (content == null) return null;
      final List<Element> divs = content.getElementsByTagName('div')[0].querySelectorAll('div[style="margin:0px auto;overflow:hidden;"]');
      if (divs.isEmpty) return null;
      final List<Element> spans = divs[0].getElementsByTagName('span');
      if (spans.length < 2) return null;
      final Element span = spans[1];
      final String? bookHref = span.querySelector('a')?.attributes['href'];
      if (bookHref == null) return null;
      final List<Element> tables = content.getElementsByTagName('table');
      if (tables.isEmpty) return null;
      final Element table0 = tables[0];
      final String title = table0.querySelectorAll('span').first.querySelector('b')?.text.trim() ?? '';
      final String imgUrl = ImageUrlHelper.normalize(content.querySelectorAll('img').first.attributes['src']?.trim() ?? '');
      final int idx = bookHref.indexOf('bid=');
      if (idx == -1) return null;
      final String aid = bookHref.substring(idx + 4);

      return NovelCover(title, imgUrl, aid);
    } catch (e) {
      return null;
    }
  }

  static Content getContent(String html) {
    // 解析HTML并提取核心内容
    Document document = parse(html);
    Element contentElement = document.getElementById('content')!;

    // 提取所有img标签的src属性到List
    List<String> imgSrcList = [];
    List<Element> imgElements = contentElement.querySelectorAll('img');
    for (var img in imgElements) {
      String? src = img.attributes['src'];
      if (src != null && src.isNotEmpty) {
        imgSrcList.add(ImageUrlHelper.normalize(src));
      }
    }

    // 移除指定元素（比如id=contentdp的ul）
    contentElement.querySelectorAll('ul#contentdp').forEach((e) => e.remove());

    // 去除文本首尾的空行（核心处理）
    // 正则说明：^[\n\s]* 匹配开头的所有换行/空白；[\n\s]*$ 匹配结尾的所有换行/空白
    String trimmedText = contentElement.text.replaceAll(RegExp(r'^[\n\s]*|[\n\s]*$'), '');

    // 按空行分割成段落列表（兼容含空格的空行）
    List<String> paragraphs = trimmedText.split(RegExp(r'\n\s*\n'));

    // 处理每个段落，仅第一行加缩进
    List<String> processedParagraphs = paragraphs.map((paragraph) {
      String trimmedPara = paragraph.trim();
      if (trimmedPara.isEmpty) {
        return '';
      }
      List<String> lines = paragraph.split('\n');
      if (lines.isNotEmpty) {
        lines[0] = '   ${lines[0]}'; // 仅首行加3个空格
      }
      return lines.join('\n');
    }).toList();

    // 拼接段落，保留段落间空行，确保最终文本无首尾空行
    String finalText = processedParagraphs.join('\n\n').trim();

    // 从纯文本中移除图片链接
    for (var src in imgSrcList) {
      finalText = finalText.replaceAll(src, '');
    }

    return Content(text: finalText, images: imgSrcList);
  }
}
