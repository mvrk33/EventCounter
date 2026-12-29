import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Shows [wanted], or [other] where the place is too narrow for the longest
/// word of [wanted]. Unlike a [LayoutBuilder] it can be asked for its height.
class FirstThatFits extends MultiChildRenderObjectWidget {
  FirstThatFits({super.key, required Widget wanted, required Widget other})
      : super(children: <Widget>[wanted, other]);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFirst();

  @override
  MultiChildRenderObjectElement createElement() => _FirstElement(this);
}

class _FirstElement extends MultiChildRenderObjectElement {
  _FirstElement(super.widget);

  /// Only the one that is shown counts as seen.
  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) {
    final RenderBox? shown = (renderObject as _RenderFirst)._shown;
    visitChildren((Element child) {
      if (child.renderObject == shown) visitor(child);
    });
  }
}

class _ParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderFirst extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _ParentData> {
  RenderBox? _shown;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ParentData) child.parentData = _ParentData();
  }

  RenderBox _pick(double width) =>
      firstChild!.getMinIntrinsicWidth(double.infinity) <= width
          ? firstChild!
          : lastChild!;

  @override
  double computeMinIntrinsicWidth(double height) =>
      math.min(firstChild!.getMinIntrinsicWidth(height),
          lastChild!.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) =>
      firstChild!.getMaxIntrinsicWidth(height);

  @override
  double computeMinIntrinsicHeight(double width) =>
      _pick(width).getMinIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _pick(width).getMaxIntrinsicHeight(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _pick(constraints.maxWidth).getDryLayout(constraints);

  @override
  double? computeDryBaseline(
          BoxConstraints constraints, TextBaseline baseline) =>
      _pick(constraints.maxWidth).getDryBaseline(constraints, baseline);

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _shown!.getDistanceToActualBaseline(baseline);

  @override
  void performLayout() {
    final RenderBox shown = _pick(constraints.maxWidth);
    if (shown != _shown) {
      _shown = shown;
      markNeedsSemanticsUpdate();
    }
    // Both, as nothing may be left without a size.
    for (final RenderBox child in <RenderBox>[firstChild!, lastChild!]) {
      child.layout(constraints, parentUsesSize: child == shown);
    }
    size = shown.size;
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      context.paintChild(_shown!, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      _shown!.hitTest(result, position: position);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_shown case final RenderBox shown) visitor(shown);
  }
}
