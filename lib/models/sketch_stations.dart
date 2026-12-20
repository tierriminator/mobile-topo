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
  factory SketchStations.of(
    Survey survey, [
    Map<Point, StationPosition>? positions,
  ]) {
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
    Sketch sketch,
    Map<Point, Offset> stations,
    Section section,
  ) => sketch.moved(sketch.originIn(stations, section.survey.distinctStations));

  /// [section] with its sketches, given in world coordinates where [outline]
  /// and [sideView] are true, made relative to their anchors
  Section anchored(
    Section section, {
    required bool outline,
    required bool sideView,
  }) => section.copyWith(
    outlineSketch: outline
        ? section.outlineSketch.relativeTo(
            this.outline,
            section.survey.distinctStations,
          )
        : null,
    sideViewSketch: sideView
        ? section.sideViewSketch.relativeTo(
            this.sideView,
            section.survey.distinctStations,
          )
        : null,
  );

  /// [after], which is [before] of [cave] with its survey changed, with its
  /// sketches following the change of their anchor stations: a renamed
  /// anchor is renamed in the sketch too, and for one no longer in the
  /// survey, the sketch is anchored at the section's first remaining
  /// station and moved so that it stays where it was drawn
  static Section following(Cave cave, Section before, Section after) {
    if (identical(before.survey, after.survey)) return after;
    final renamed = before.survey.renamedStationsIn(after.survey);
    final remaining = after.survey.stations;
    final candidates = after.survey.distinctStations;

    // Positions are computed only if an anchor is gone
    late final stationsBefore = SketchStations.of(cave.combinedSurvey);
    late final stationsAfter = SketchStations.of(
      cave.replaceSection(after).combinedSurvey,
    );

    Sketch follow(
      Sketch sketch,
      Map<Point, Offset> Function(SketchStations) view,
    ) {
      final anchor = sketch.anchor;
      if (anchor == null) return sketch;
      if (renamed[anchor] case final renamedTo?) {
        return sketch.anchoredAt(renamedTo);
      }
      if (remaining.contains(anchor)) return sketch;

      final from = view(stationsBefore)[anchor];
      final placed = view(stationsAfter);
      final newAnchor = sketch.anchorIn(placed, candidates);
      if (from == null || newAnchor == null) return sketch;
      return sketch.moved(from - placed[newAnchor]!).anchoredAt(newAnchor);
    }

    final outline = follow(after.outlineSketch, (s) => s.outline);
    final sideView = follow(after.sideViewSketch, (s) => s.sideView);
    if (identical(outline, after.outlineSketch) &&
        identical(sideView, after.sideViewSketch)) {
      return after;
    }
    return after.copyWith(outlineSketch: outline, sideViewSketch: sideView);
  }
}
