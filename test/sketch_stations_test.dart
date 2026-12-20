import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_topo/models/cave.dart';
import 'package:mobile_topo/models/sketch.dart';
import 'package:mobile_topo/models/sketch_stations.dart';
import 'package:mobile_topo/models/survey.dart';

Section _section(ReferencePoint entrance,
        {Sketch outline = const Sketch(), Sketch sideView = const Sketch()}) =>
    Section(
      id: 'section',
      name: 'Section',
      survey: Survey(
        stretches: const [MeasuredDistance(Point(1, 0), Point(1, 1), 5, 90, 0)],
        referencePoints: [entrance],
      ),
      outlineSketch: outline,
      sideViewSketch: sideView,
      createdAt: DateTime(2026),
      modifiedAt: DateTime(2026),
    );

Cave _cave(Section section) => Cave(
      id: 'cave',
      name: 'Cave',
      sections: [section],
      createdAt: DateTime(2026),
      modifiedAt: DateTime(2026),
    );

void main() {
  const stroke = Stroke(
      points: [Offset(1, 2), Offset(3, 4)], color: SketchColors.black);
  const sketch = Sketch(anchor: Point(1, 1), strokes: [stroke]);

  test('places sketches at their anchor', () {
    final section = _section(const ReferencePoint(Point(1, 0), 100, 200, 300),
        outline: sketch, sideView: sketch);
    final stations = SketchStations.of(_cave(section).combinedSurvey);

    expect(stations.outlineInWorld(section).strokes.single.points,
        const [Offset(106, -198), Offset(108, -196)]);
    expect(stations.sideViewInWorld(section).strokes.single.points,
        const [Offset(6, -298), Offset(8, -296)]);
  });

  test('sketches move with the reference point', () {
    final section = _section(
        const ReferencePoint(Point(1, 0), 2600000, 1200000, 500),
        outline: sketch);
    final stations = SketchStations.of(_cave(section).combinedSurvey);

    expect(stations.outlineInWorld(section).strokes.single.points,
        const [Offset(2600006, -1199998), Offset(2600008, -1199996)]);
  });

  test('anchors sketches in world coordinates', () {
    final world = _section(const ReferencePoint(Point(1, 0), 100, 200, 300),
        outline: const Sketch(strokes: [
          Stroke(
              points: [Offset(101, -199), Offset(106, -200)],
              color: SketchColors.black),
        ]),
        sideView: sketch);
    final stations = SketchStations.of(_cave(world).combinedSurvey);

    final anchored = stations.anchored(world, outline: true, sideView: false);

    expect(anchored.outlineSketch.anchor, const Point(1, 0));
    expect(anchored.outlineSketch.strokes.single.points,
        const [Offset(1, 1), Offset(6, 0)]);
    expect(identical(anchored.sideViewSketch, sketch), isTrue);
  });
}
