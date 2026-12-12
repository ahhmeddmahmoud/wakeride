import 'package:flutter/widgets.dart';

/// A StreamBuilder that creates its stream once, not on every rebuild.
/// Give it a new key when the stream has to change (another user).
class CachedStreamBuilder<T> extends StatefulWidget {
  const CachedStreamBuilder({
    super.key,
    required this.create,
    required this.builder,
  });

  final Stream<T> Function() create;
  final AsyncWidgetBuilder<T> builder;

  @override
  State<CachedStreamBuilder<T>> createState() => _CachedStreamBuilderState<T>();
}

class _CachedStreamBuilderState<T> extends State<CachedStreamBuilder<T>> {
  late final Stream<T> _stream = widget.create();

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<T>(stream: _stream, builder: widget.builder);
}