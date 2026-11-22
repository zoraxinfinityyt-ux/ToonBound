import 'package:flutter/material.dart';

import '../core/theme/tokens.dart';

/// Grid of images attached to a post. Tap opens a full-screen, zoomable viewer.
class PostImageGrid extends StatelessWidget {
  const PostImageGrid({super.key, required this.urls});
  final List<String> urls;

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) return const SizedBox.shrink();
    final c = context.mv;
    Widget tile(int i, {double? aspect}) {
      final img = Semantics(
        button: true,
        label: 'Image ${i + 1} of ${urls.length}, open full screen',
        child: GestureDetector(
          onTap: () => openImageViewer(context, urls, initial: i),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              urls[i],
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              loadingBuilder: (_, child, p) => p == null ? child : ColoredBox(color: c.surfaceHigh),
              errorBuilder: (_, _, _) => ColoredBox(
                color: c.surfaceHigh,
                child: Center(child: Icon(Icons.broken_image_outlined, color: c.inkFaint)),
              ),
            ),
          ),
        ),
      );
      return aspect == null ? img : AspectRatio(aspectRatio: aspect, child: img);
    }

    if (urls.length == 1) {
      return ConstrainedBox(constraints: const BoxConstraints(maxHeight: 420), child: tile(0, aspect: 16 / 10));
    }
    return LayoutBuilder(builder: (context, box) {
      const gap = 6.0;
      final w = (box.maxWidth - gap) / 2;
      final h = w.clamp(0.0, 240.0);
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (var i = 0; i < urls.length; i++)
          SizedBox(
            // An odd last image spans the full row.
            width: (urls.length.isOdd && i == urls.length - 1) ? box.maxWidth : w,
            height: h,
            child: tile(i),
          ),
      ]);
    });
  }
}

Future<void> openImageViewer(BuildContext context, List<String> urls, {int initial = 0}) {
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
    opaque: false,
    barrierColor: Colors.black,
    pageBuilder: (_, _, _) => _ImageViewer(urls: urls, initial: initial),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  ));
}

class _ImageViewer extends StatefulWidget {
  const _ImageViewer({required this.urls, required this.initial});
  final List<String> urls;
  final int initial;

  @override
  State<_ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<_ImageViewer> {
  late final _pages = PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        leading: IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        title: widget.urls.length > 1 ? Text('${_index + 1} / ${widget.urls.length}') : null,
      ),
      body: PageView.builder(
        controller: _pages,
        itemCount: widget.urls.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (_, i) => InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: Image.network(widget.urls[i], fit: BoxFit.contain, semanticLabel: 'Image ${i + 1}'),
          ),
        ),
      ),
    );
  }
}
