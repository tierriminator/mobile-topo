import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_topo/controllers/selection_state.dart';
import 'package:mobile_topo/models/cave.dart';
import 'package:mobile_topo/models/sketch.dart';
import 'package:mobile_topo/models/sketch_stations.dart';
import 'package:mobile_topo/models/survey.dart';

Section _section(
  ReferencePoint entrance, {
  Sketch outline = const Sketch(),
  Sketch sideView = const Sketch(),
}) => Section(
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
    points: [Offset(1, 2), Offset(3, 4)],
    color: SketchColors.black,
  );
  const sketch = Sketch(anchor: Point(1, 1), strokes: [stroke]);

  test('places sketches at their anchor', () {
    final section = _section(
      const ReferencePoint(Point(1, 0), 100, 200, 300),
      outline: sketch,
      sideView: sketch,
    );
    final stations = SketchStations.of(_cave(section).combinedSurvey);

    expect(stations.outlineInWorld(section).strokes.single.points, const [
      Offset(106, -198),
      Offset(108, -196),
    ]);
    expect(stations.sideViewInWorld(section).strokes.single.points, const [
      Offset(6, -298),
      Offset(8, -296),
    ]);
  });

  test('sketches move with the reference point', () {
    final section = _section(
      const ReferencePoint(Point(1, 0), 2600000, 1200000, 500),
      outline: sketch,
    );
    final stations = SketchStations.of(_cave(section).combinedSurvey);

    expect(stations.outlineInWorld(section).strokes.single.points, const [
      Offset(2600006, -1199998),
      Offset(2600008, -1199996),
    ]);
  });

  test('anchors sketches in world coordinates', () {
    final world = _section(
      const ReferencePoint(Point(1, 0), 100, 200, 300),
      outline: const Sketch(
        strokes: [
          Stroke(
            points: [Offset(101, -199), Offset(106, -200)],
            color: SketchColors.black,
          ),
        ],
      ),
      sideView: sketch,
    );
    final stations = SketchStations.of(_cave(world).combinedSurvey);

    final anchored = stations.anchored(world, outline: true, sideView: false);

    expect(anchored.outlineSketch.anchor, const Point(1, 0));
    expect(anchored.outlineSketch.strokes.single.points, const [
      Offset(1, 1),
      Offset(6, 0),
    ]);
    expect(identical(anchored.sideViewSketch, sketch), isTrue);
  });

  group('following survey changes', () {
    // 1.0 at the entrance, 1.1 5 m east, 1.2 3 m north of it, 1.3 4 m on
    const survey = Survey(
      stretches: [
        MeasuredDistance(Point(1, 0), Point(1, 1), 5, 90, 0),
        MeasuredDistance(Point(1, 1), Point(1, 2), 3, 0, 0),
        MeasuredDistance(Point(1, 2), Point(1, 3), 4, 0, 0),
      ],
      referencePoints: [ReferencePoint(Point(1, 0), 100, 200, 300)],
    );
    Section withSketch(Survey survey, Sketch sketch) => _section(
      survey.referencePoints.single,
      outline: sketch,
      sideView: sketch,
    ).copyWith(survey: survey);

    /// [section]'s sketches in world coordinates, in a cave of its own
    (List<Offset>, List<Offset>) inWorld(Section section) {
      final stations = SketchStations.of(_cave(section).combinedSurvey);
      return (
        stations.outlineInWorld(section).strokes.single.points,
        stations.sideViewInWorld(section).strokes.single.points,
      );
    }

    void expectNear(List<Offset> actual, List<Offset> expected) {
      for (var i = 0; i < expected.length; i++) {
        expect((actual[i] - expected[i]).distance, lessThan(1e-9));
      }
    }

    test('rename the anchor with renumbering', () {
      final before = withSketch(
        survey,
        const Sketch(anchor: Point(1, 2), strokes: [stroke]),
      );
      final renumbered = survey
          .updateStretchAt(
            0,
            survey.stretches[0].copyWith(to: const Point(1, 5)),
          )
          .renumberFrom(0);

      final after = SketchStations.following(
        _cave(before),
        before,
        before.copyWith(survey: renumbered),
      );

      expect(after.outlineSketch.anchor, const Point(1, 6));
      expect(after.sideViewSketch.anchor, const Point(1, 6));
      expect(after.outlineSketch.strokes.single.points, stroke.points);
    });

    test('keep the drawing in place when the anchor is deleted', () {
      final before = withSketch(
        survey,
        const Sketch(anchor: Point(1, 3), strokes: [stroke]),
      );
      final (outline, sideView) = inWorld(before);

      final after = SketchStations.following(
        _cave(before),
        before,
        before.copyWith(survey: survey.removeStretchesAt({2})),
      );

      // The section's first station
      expect(after.outlineSketch.anchor, const Point(1, 0));
      expect(after.sideViewSketch.anchor, const Point(1, 0));
      final (outlineAfter, sideViewAfter) = inWorld(after);
      expectNear(outlineAfter, outline);
      expectNear(sideViewAfter, sideView);
    });

    test('leave sketches whose anchor stays as they are', () {
      final before = withSketch(
        survey,
        const Sketch(anchor: Point(1, 1), strokes: [stroke]),
      );
      final changed = before.copyWith(
        survey: survey.updateStretchAt(
          2,
          survey.stretches[2].copyWith(distance: 6),
        ),
      );

      final after = SketchStations.following(_cave(before), before, changed);
      expect(identical(after, changed), isTrue);
    });

    test('are applied to changes of the selected section', () {
      final before = withSketch(
        survey,
        const Sketch(anchor: Point(1, 3), strokes: [stroke]),
      );
      final selection = SelectionState()..selectSection(_cave(before), before);

      final after = selection.changeSection(
        before.id,
        (s) => s.copyWith(survey: survey.removeStretchesAt({2})),
      )!;

      expect(after.outlineSketch.anchor, const Point(1, 0));
      expect(selection.selectedSection, same(after));
    });
  });
}
