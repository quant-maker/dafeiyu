/// 他在想、在干活的时候，主人说的话排在这里。
///
/// 以前这一栏是「忙就吞掉」：发送键变成停止键，回车什么也不发生，话就没了。
/// 现在排着，他这一轮说完自动接着发下一句。
library;

class QueuedSay {
  const QueuedSay({required this.text, this.image});

  final String text;
  final String? image;
}

class ChatQueue {
  final List<QueuedSay> _items = <QueuedSay>[];

  int get length => _items.length;
  bool get isEmpty => _items.isEmpty;
  bool get isNotEmpty => _items.isNotEmpty;

  List<QueuedSay> get items => List<QueuedSay>.unmodifiable(_items);

  QueuedSay operator [](int index) => _items[index];

  void add(QueuedSay item) => _items.add(item);

  /// 取下一句（先进先出）。空队列给 null，调用方别硬发。
  QueuedSay? take() => _items.isEmpty ? null : _items.removeAt(0);

  bool removeAt(int index) {
    if (index < 0 || index >= _items.length) return false;
    _items.removeAt(index);
    return true;
  }

  void clear() => _items.clear();
}
