import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../looks/look_views.dart';
import '../../looks/pages/look_parts.dart';
import '../../looks/views/quiet_parts.dart';
import '../day_facts.dart';
import '../widgets/special_parts.dart';

/// What humanity did for the first time, on a line of time.
class FirstsPage extends ConsumerWidget {
  const FirstsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<DayFact> firsts =
        ref.watch(dayFactsProvider).all(FactKind.history);
    return SpecialPage(
      title: 'Firsts of humanity',
      slivers: <Widget>[
        SliverList.builder(
          itemCount: firsts.length,
          itemBuilder: (_, int i) => LookWidth(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: LookCard.side),
              child: _First(firsts[i],
                  isFirst: i == 0,
                  isLast: i == firsts.length - 1,
                  hasYear: i == 0 || firsts[i].year != firsts[i - 1].year),
            ),
          ),
        ),
        if (firsts.isEmpty)
          const SliverToBoxAdapter(child: SpecialNote('Nothing here yet.')),
      ],
    );
  }
}

class _First extends StatelessWidget {
  const _First(this.fact,
      {required this.isFirst, required this.isLast, required this.hasYear});

  final DayFact fact;
  final bool isFirst;
  final bool isLast;
  final bool hasYear;

  @override
  Widget build(BuildContext context) {
    final LookStyle style = LookStyle.of(context);
    final Color red =
        readableOn(style.ground, const Color(0xFFA92440), contrast: 4.5);
    final bool tight = isTight(context);
    final Widget? year = fact.year == null
        ? null
        : Text('${fact.year}',
            textScaler: quietScaler(context, 18, 30),
            style: quietText(context, 18,
                weight: FontWeight.w700, height: 1.3, color: red));
    return MergeSemantics(
      child: CustomPaint(
        painter: _TimeLine(
            x: tight ? 6 : 68,
            y: tight ? 19 : 35,
            line: style.line,
            dot: red,
            isFirst: isFirst,
            isLast: isLast),
        child: Padding(
          padding: EdgeInsets.only(left: tight ? 22 : 0, bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (tight && year != null) year,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (!tight)
                    SizedBox(
                      width: 84,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 22, right: 26),
                        child: hasYear && year != null
                            ? FittedBox(
                                alignment: Alignment.centerRight,
                                fit: BoxFit.scaleDown,
                                child: year)
                            : null,
                      ),
                    ),
                  Expanded(
                    child: SpecialCard(
                      child: SpecialRow(
                        lead: SpecialTile(fact.picture,
                            color: const Color(0xFFA92440)),
                        title: fact.title,
                        text: fact.text,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The line on which the years stand, with a point for this one.
class _TimeLine extends CustomPainter {
  const _TimeLine(
      {required this.x,
      required this.y,
      required this.line,
      required this.dot,
      required this.isFirst,
      required this.isLast});

  final double x;
  final double y;
  final Color line;
  final Color dot;
  final bool isFirst;
  final bool isLast;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawLine(
          Offset(x, isFirst ? y : 0),
          Offset(x, isLast ? y : size.height),
          Paint()
            ..color = line
            ..strokeWidth = 4)
      ..drawCircle(Offset(x, y), 6, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_TimeLine old) =>
      old.x != x ||
      old.y != y ||
      old.line != line ||
      old.dot != dot ||
      old.isFirst != isFirst ||
      old.isLast != isLast;
}
