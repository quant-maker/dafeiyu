/// 把电脑上 DSH 自己的网页原样搬到手机上。
///
/// 为什么不自己重新画一套会话列表：DSH 的会话、继续聊、审批、工具细节全在那
/// 个页面里，而且是它自己那套 API 和鉴权。自己重画一遍等于永远落后一个版本，
/// 还会漏掉审批这类关键交互。这里只做一件对的事——让那个页面能在手机上打开。
library;

export 'remote_page_io.dart' if (dart.library.html) 'remote_page_web.dart';
