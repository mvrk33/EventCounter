import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// What a [TopSliver] is made of.
enum TopPart { ground, picture, card, bar }

/// The top of the first tab: a large picture on coloured ground with the titles
/// over it, and the round corners of the sheet that lies on it. Scrolled up, the
/// titles stay, and what is left of the ground shrinks to a small card.
///
/// Everything is done while painting: scrolling builds and lays out nothing.
/// When it stops between the two, it goes on to the nearer one.
class TopSliver extends StatefulWidget {
  const TopSliver({
    super.key,
    required this.ground,
    required this.picture,
    this.card,
    required this.bar,
    required this.sheet,
  });

  /// Behind everything, as large as the whole.
  final Widget ground;

  /// Below the titles. Its last [sheetOverlap] are behind the corners of the
  /// sheet.
  final Widget picture;

  /// What stands on the small card, of [cardHeight]. Null if there is no room to
  /// keep one in view.
  final Widget? card;

  /// The titles.
  final Widget bar;

  /// The colour of the page, which hides what scrolls below the small card.
  final Color sheet;

  static const double sheetRadius = 30;

  /// The sheet begins as much above the end of the picture.
  static const double sheetOverlap = 30;

  /// So much of the sheet is part of the picture, and not of what follows.
  static const double _sheetTop = 16;
  static const double cardHeight = 62;
  static const double _cardSide = 16;
  static const double _cardAbove = 12;
  static const double _cardBelow = 8;

  @override
  State<TopSliver> createState() => _TopSliverState();
}

class _TopSliverState extends State<TopSliver> {
  final GlobalKey _top = GlobalKey();
  ScrollPosition? _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ScrollPosition? position = Scrollable.maybeOf(context)?.position;
    if (position == _position) return;
    _position?.isScrollingNotifier.removeListener(_onScrolling);
    _position = position?..isScrollingNotifier.addListener(_onScrolling);
  }

  @override
  void dispose() {
    _position?.isScrollingNotifier.removeListener(_onScrolling);
    super.dispose();
  }

  void _onScrolling() {
    if (_position!.isScrollingNotifier.value) return;
    // Not while the last scrolling is still being ended.
    WidgetsBinding.instance.addPostFrameCallback((_) => _settle());
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _settle() {
    final ScrollPosition? position = _position;
    if (!mounted || position == null || position.isScrollingNotifier.value) {
      return;
    }
    final RenderObject? top = _top.currentContext?.findRenderObject();
    if (top is! _RenderTop) return;
    final double? end = top.nearerEnd(position.pixels);
    if (end == null || end > position.maxScrollExtent) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(end);
    } else {
      position.animateTo(end,
          duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) => _Top(key: _top, parts: widget);
}

class _Top extends SlottedMultiChildRenderObjectWidget<TopPart, RenderBox> {
  const _Top({super.key, required this.parts});

  final TopSliver parts;

  @override
  Iterable<TopPart> get slots => TopPart.values;

  @override
  Widget? childForSlot(TopPart slot) => switch (slot) {
        TopPart.ground => parts.ground,
        TopPart.picture => parts.picture,
        TopPart.card => parts.card,
        TopPart.bar => parts.bar,
      };

  @override
  SlottedContainerRenderObjectMixin<TopPart, RenderBox> createRenderObject(
          BuildContext context) =>
      _RenderTop(parts.sheet);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderTop).sheet = parts.sheet;
}

class _RenderTop extends RenderSliver
    with SlottedContainerRenderObjectMixin<TopPart, RenderBox> {
  _RenderTop(this._sheet);

  Color _sheet;
  set sheet(Color color) {
    if (color == _sheet) return;
    _sheet = color;
    markNeedsPaint();
  }

  RenderBox get _ground => childForSlot(TopPart.ground)!;
  RenderBox get _picture => childForSlot(TopPart.picture)!;
  RenderBox? get _card => childForSlot(TopPart.card);
  RenderBox get _bar => childForSlot(TopPart.bar)!;

  /// The last part of the way, on which the ground becomes the small card.
  static const double _way = 64;

  double _barHeight = 0;

  /// How much of the sliver is seen, and how far it is scrolled.
  double _seen = 0;
  double _scrolled = 0;

  /// 0 for the picture, 1 for the small card.
  double _shrunk = 0;

  /// Between these two scroll offsets the ground becomes the small card. Null if
  /// there is none.
  (double, double)? _change;

  /// Where the page should stop instead of [offset], or null if it may stay.
  double? nearerEnd(double offset) => switch (_change) {
        (final double from, final double to)
            when offset > from + 0.5 && offset < to - 0.5 =>
          offset - from < to - offset ? from : to,
        _ => null,
      };

  final LayerHandle<ClipPathLayer> _clip = LayerHandle<ClipPathLayer>();
  final LayerHandle<ClipRectLayer> _pictureClip = LayerHandle<ClipRectLayer>();
  final LayerHandle<OpacityLayer> _pictureFade = LayerHandle<OpacityLayer>();
  final LayerHandle<OpacityLayer> _cardFade = LayerHandle<OpacityLayer>();

  @override
  Iterable<RenderBox> get children => <RenderBox>[
        // They come one after the other.
        for (final TopPart part in TopPart.values)
          if (childForSlot(part) case final RenderBox child) child,
      ];

  /// The opacity needs layers of its own.
  @override
  bool get alwaysNeedsCompositing => true;

  bool get _isCard => _card != null && _shrunk > 0.5;

  @override
  void performLayout() {
    final double width = constraints.crossAxisExtent;
    final BoxConstraints wide = BoxConstraints.tightFor(width: width);
    _bar.layout(wide, parentUsesSize: true);
    _picture.layout(wide, parentUsesSize: true);
    _barHeight = _bar.size.height;
    final double all = _barHeight + _picture.size.height;
    _ground.layout(BoxConstraints.tight(Size(width, all)));
    _card?.layout(BoxConstraints.tight(Size(
        math.max(0, width - 2 * TopSliver._cardSide), TopSliver.cardHeight)));
    final double extent =
        all - TopSliver.sheetOverlap + TopSliver._sheetTop;
    final double least = math.min(
        extent,
        _barHeight +
            (_card == null
                ? 14
                : TopSliver._cardAbove +
                    TopSliver.cardHeight +
                    TopSliver._cardBelow));
    final bool wasCard = _isCard;
    _scrolled = math.min(constraints.scrollOffset, extent - least);
    _seen = extent - _scrolled;
    final double way = math.min(_way, math.max(1, extent - least));
    _shrunk =
        _card == null ? 0 : (1 - (_seen - least) / way).clamp(0.0, 1.0);
    _change = _card == null ? null : (extent - least - way, extent - least);
    if (wasCard != _isCard) markNeedsSemanticsUpdate();
    final double paint = math.min(_seen, constraints.remainingPaintExtent);
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintExtent: paint,
      layoutExtent: (extent - constraints.scrollOffset).clamp(0.0, paint),
      maxPaintExtent: extent,
      maxScrollObstructionExtent: least,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
      hasVisualOverflow: true,
    );
  }

  Offset _offsetOf(RenderObject child) => child == _picture
      ? Offset(0, _barHeight - _scrolled)
      : child == _card
          ? Offset(TopSliver._cardSide, _barHeight + TopSliver._cardAbove)
          : Offset.zero;

  @override
  double childMainAxisPosition(RenderObject child) => _offsetOf(child).dy;

  @override
  double childCrossAxisPosition(RenderObject child) => _offsetOf(child).dx;

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    final Offset offset = _offsetOf(child);
    transform.translateByDouble(offset.dx, offset.dy, 0, 1);
  }

  /// All that is coloured: the rest is the sheet.
  Path _shape(double width) {
    final double t = _shrunk;
    final double sheet = _seen - TopSliver._sheetTop;
    if (t == 0) {
      // The corners become flat before the card leaves the edges.
      final double left = _card == null
          ? 1
          : ((sheet - _barHeight - _way) / _way).clamp(0.0, 1.0);
      return _cornered(width, sheet, TopSliver.sheetRadius * left);
    }
    // It comes out from behind the titles, so that there is no gap above it.
    final Rect from = Rect.fromLTRB(0, _barHeight - 24, width, sheet);
    final Rect to = Rect.fromLTWH(
        TopSliver._cardSide,
        _barHeight + TopSliver._cardAbove,
        width - 2 * TopSliver._cardSide,
        TopSliver.cardHeight);
    return _cornered(width, _barHeight - 2, TopSliver.sheetRadius * t)
      ..addRRect(RRect.fromRectAndRadius(
          Rect.lerp(from, to, t)!, Radius.circular(20 * t)));
  }

  /// Down to [bottom], and further at both sides around the round corners of
  /// what lies on it.
  static Path _cornered(double width, double bottom, double radius) {
    final double r = math.min(radius, width / 2);
    return Path()
      ..lineTo(width, 0)
      ..lineTo(width, bottom + r)
      ..arcToPoint(Offset(width - r, bottom),
          radius: Radius.circular(r), clockwise: false)
      ..lineTo(r, bottom)
      ..arcToPoint(Offset(0, bottom + r),
          radius: Radius.circular(r), clockwise: false)
      ..close();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!geometry!.visible) return;
    final double width = constraints.crossAxisExtent;
    final double t = _shrunk;
    final double pictureOpacity = (1 - 2.2 * t).clamp(0.0, 1.0);
    if (t > 0) {
      context.canvas.drawRect(offset & Size(width, _seen),
          Paint()..color = _sheet);
    }
    _clip.layer = context.pushClipPath(
      true,
      offset,
      Rect.fromLTWH(0, 0, width, _seen + TopSliver.sheetRadius),
      _shape(width),
      (PaintingContext context, Offset offset) {
        context.paintChild(_ground, offset);
        if (pictureOpacity == 0) {
          _pictureClip.layer = null;
          _pictureFade.layer = null;
          return;
        }
        // Nothing goes behind the titles.
        _pictureClip.layer = context.pushClipRect(
          true,
          offset,
          Rect.fromLTRB(0, _barHeight, width, _seen + TopSliver.sheetRadius),
          (PaintingContext context, Offset offset) {
            final Offset at = offset + _offsetOf(_picture);
            if (pictureOpacity == 1) {
              _pictureFade.layer = null;
              context.paintChild(_picture, at);
            } else {
              _pictureFade.layer = context.pushOpacity(
                at,
                (pictureOpacity * 255).round(),
                (PaintingContext context, Offset offset) =>
                    context.paintChild(_picture, offset),
                oldLayer: _pictureFade.layer,
              );
            }
          },
          oldLayer: _pictureClip.layer,
        );
      },
      oldLayer: _clip.layer,
    );
    if (_card case final RenderBox card when t > 0.5) {
      _cardFade.layer = context.pushOpacity(
        offset + _offsetOf(card),
        ((2 * t - 1) * 255).round(),
        (PaintingContext context, Offset offset) =>
            context.paintChild(card, offset),
        oldLayer: _cardFade.layer,
      );
    } else {
      _cardFade.layer = null;
    }
    context.paintChild(_bar, offset);
  }

  @override
  bool hitTestChildren(SliverHitTestResult result,
      {required double mainAxisPosition, required double crossAxisPosition}) {
    final Offset position = Offset(crossAxisPosition, mainAxisPosition);
    final BoxHitTestResult boxes = BoxHitTestResult.wrap(result);
    bool hits(RenderBox child) => boxes.addWithPaintOffset(
          offset: _offsetOf(child),
          position: position,
          hitTest: (BoxHitTestResult result, Offset at) =>
              child.hitTest(result, position: at),
        );
    if (hits(_bar)) return true;
    if (mainAxisPosition < _barHeight) return false;
    return hits(_isCard ? _card! : _picture);
  }

  /// What scrolls below the small card cannot be tapped through it.
  @override
  bool hitTestSelf(
          {required double mainAxisPosition,
          required double crossAxisPosition}) =>
      true;

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    visitor(_bar);
    visitor(_isCard ? _card! : _picture);
  }

  @override
  void dispose() {
    _clip.layer = null;
    _pictureClip.layer = null;
    _pictureFade.layer = null;
    _cardFade.layer = null;
    super.dispose();
  }
}

/// The end of a page that begins with a [TopSliver]. If the page is so short that
/// it would end while the picture becomes the small card, it is made longer, and
/// can be scrolled on to the card.
class TopSliverEnd extends LeafRenderObjectWidget {
  const TopSliverEnd({super.key});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTopEnd();
}

class _RenderTopEnd extends RenderSliver {
  @override
  void performLayout() {
    // The first sliver was laid out before this one.
    final RenderObject? first = switch (parent) {
      final RenderViewport viewport => viewport.firstChild,
      _ => null,
    };
    double extent = 0;
    if (first is _RenderTop) {
      if (first._change case (final double from, final double to)) {
        final double last = constraints.precedingScrollExtent -
            constraints.viewportMainAxisExtent;
        if (last > from && last < to) extent = to - last;
      }
    }
    final double paint = calculatePaintOffset(constraints, from: 0, to: extent);
    geometry = SliverGeometry(
        scrollExtent: extent, paintExtent: paint, maxPaintExtent: extent);
  }

  @override
  void paint(PaintingContext context, Offset offset) {}
}

/// Stays below the titles beside what scrolls, down to the end of the page.
class StayingSliver extends SingleChildRenderObjectWidget {
  const StayingSliver({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderStaying();
}

class _RenderStaying extends RenderSliverSingleBoxAdapter {
  @override
  void performLayout() {
    final double above = constraints.precedingScrollExtent;
    final double height =
        math.max(0, constraints.viewportMainAxisExtent - above);
    child!.layout(BoxConstraints.tight(
        Size(constraints.crossAxisExtent, height)));
    final double end = constraints.overlap + height;
    geometry = SliverGeometry(
      scrollExtent: height,
      paintExtent: math.min(end, constraints.remainingPaintExtent),
      layoutExtent: (height - constraints.scrollOffset)
          .clamp(0.0, constraints.remainingPaintExtent),
      maxPaintExtent: end,
      hasVisualOverflow: true,
    );
    (child!.parentData! as SliverPhysicalParentData).paintOffset =
        Offset(0, math.max(0, constraints.overlap));
  }

  @override
  double childMainAxisPosition(RenderBox child) =>
      math.max(0, constraints.overlap);
}
