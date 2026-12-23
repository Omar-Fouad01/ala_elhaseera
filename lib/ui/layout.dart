import 'package:flutter/material.dart';

/// تخطيط متكيّف: عمودين على الشاشات العريضة (أفقي)، وعمود واحد قابل للتمرير على الضيقة.
class TwoPane extends StatelessWidget {
  final Widget main;
  final Widget side;
  final int mainFlex;
  final int sideFlex;
  final double breakpoint;

  const TwoPane({
    super.key,
    required this.main,
    required this.side,
    this.mainFlex = 3,
    this.sideFlex = 2,
    this.breakpoint = 700,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth >= breakpoint) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: mainFlex,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(6),
                child: main,
              ),
            ),
            Expanded(
              flex: sideFlex,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(6),
                child: side,
              ),
            ),
          ],
        );
      }
      return SingleChildScrollView(
        padding: const EdgeInsets.all(6),
        child: Column(children: [main, const SizedBox(height: 12), side]),
      );
    });
  }
}
