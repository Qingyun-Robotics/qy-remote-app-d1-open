import 'package:flutter/material.dart';

/// The same studio render is used across the fleet and device detail views.
class PatrolDogRender extends StatelessWidget {
  const PatrolDogRender({super.key});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-.4, -.45),
          radius: 1.35,
          colors: [Color(0xfffafbf8), Color(0xffe8eeeb), Color(0xffcedbd6)],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final inset = (box.biggest.shortestSide * .065)
              .clamp(4.0, 32.0)
              .toDouble();
          return Padding(
            padding: EdgeInsets.all(inset),
            child: Image.asset(
              'assets/img/patrol_dog_render.png',
              fit: BoxFit.contain,
              width: double.infinity,
              height: double.infinity,
              filterQuality: FilterQuality.medium,
              semanticLabel: 'D1 巡检机器狗产品形象',
            ),
          );
        },
      ),
    );
  }
}
