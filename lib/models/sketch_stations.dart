import 'dart:ui';

import 'cave.dart';
import 'side_view.dart';
import 'sketch.dart';
import 'survey.dart';

/// Where the stations of a survey appear in the outline and in the side
/// view, in world coordinates with the y axis pointing down: the places
/// sketches are drawn relative to
class SketchStations {
  final Map<Point, Offset> outline;
  final Map<Point, Offset> sideView;

  const SketchStations(this.outline, this.sideView);

  /// The stations of [survey], ready for computing positions, placed from
  /// [positions] if given, else from the survey's own
  factory SketchStations.of(Survey survey,
      [Map<Point, StationPosition>? positions]) {
    final placed = positions ?? survey.computeStationPositions();
    return SketchStations(
      placed.map((id, p) => MapEntry(id, Offset(p.east, -p.north))),
      SideView.of(survey, placed).stationPositions,
    );
  }

  /// The outline sketch of [section] moved to world coordinates
  Sketch outlineInWorld(Section section) =>
      _inWorld(section.outlineSketch, outline, section);

  /// The side view sketch of [section] moved to world coordinates
  Sketch sideViewInWorld(Section section) =>
      _inWorld(section.sideViewSketch, sideView, section);

  static Sketch _inWorld(
          Sketch sketch, Map<Point, Offset> stations, Section section) =>
      sketch.moved(sketch.originIn(stations, section.survey.distinctStations));

  /// [section] with its sketches, given in world coordinates where [outline]
  /// and [sideView] are true, made relative to their anchors
  Section anchored(Section section,
          {required bool outline, required bool sideView}) =>
      section.copyWith(
        outlineSketch: outline
            ? section.outlineSketch
                .relativeTo(this.outline, section.survey.distinctStations)
            : null,
        sideViewSketch: sideView
            ? section.sideViewSketch
                .relativeTo(this.sideView, section.survey.distinctStations)
            : null,
      );
}
