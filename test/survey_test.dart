import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_topo/models/survey.dart';

void main() {
  group('Point.compareTo', () {
    test('orders by series, then by point', () {
      expect(const Point(1, 2).compareTo(const Point(1, 1)), greaterThan(0));
      expect(const Point(2, 0).compareTo(const Point(1, 9)), greaterThan(0));
      expect(const Point(1, 1).compareTo(const Point(1, 1)), 0);
    });
  });

  group('MeasuredDistance.station', () {
    Point station(Point from, Point? to) =>
        MeasuredDistance(from, to, 5, 0, 0).station;

    test('is the From station of a cross section', () {
      expect(station(const Point(1, 2), null), const Point(1, 2));
    });

    test('is the To station of a forward shot', () {
      expect(station(const Point(1, 1), const Point(1, 2)), const Point(1, 2));
    });

    test('is the From station of a backward shot', () {
      expect(station(const Point(1, 2), const Point(1, 1)), const Point(1, 2));
    });

    test('is the new series of a Start Here dummy shot', () {
      expect(station(const Point(1, 5), const Point(3, 0)), const Point(3, 0));
    });
  });

  test('without reference points the first station is at the origin', () {
    const survey = Survey(
      stretches: [
        MeasuredDistance(Point(7, 9), Point(7, 10), 0, 0, 0),
        MeasuredDistance(Point(7, 10), Point(7, 11), 5, 90, 0),
      ],
      referencePoints: [],
    );

    final positions = survey.computeStationPositions();

    expect(
      positions.keys,
      unorderedEquals(const [Point(7, 9), Point(7, 10), Point(7, 11)]),
    );
    expect(positions[const Point(7, 9)]!.east, 0);
    expect(positions[const Point(7, 11)]!.east, closeTo(5, 1e-9));
  });

  test('a long series listed last shot first gets all positions', () {
    // Each shot can only be placed after the one listed after it
    const count = 20000;
    final survey = Survey(
      stretches: [
        for (var i = count; i > 0; i--)
          MeasuredDistance(Point(1, i - 1), Point(1, i), 1, 90, 0),
      ],
      referencePoints: const [ReferencePoint(Point(1, 0), 0, 0, 0)],
    );

    final positions = survey.computeStationPositions();

    expect(positions, hasLength(count + 1));
    expect(positions[const Point(1, count)]!.east, closeTo(count, 1e-6));
  });

  test('in a loop, a station is placed by the shot first in data order', () {
    // 1.2 is reached from 1.1 before the shot from 1.0 comes up, which
    // misses it by a metre
    const survey = Survey(
      stretches: [
        MeasuredDistance(Point(1, 0), Point(1, 1), 5, 90, 0),
        MeasuredDistance(Point(1, 1), Point(1, 2), 5, 0, 0),
        MeasuredDistance(Point(1, 0), Point(1, 2), 6, 45, 0),
        MeasuredDistance(Point(1, 2), Point(1, 3), 5, 270, 0),
      ],
      referencePoints: [ReferencePoint(Point(1, 0), 0, 0, 0)],
    );

    final positions = survey.computeStationPositions();

    expect(positions[const Point(1, 2)]!.east, closeTo(5, 1e-9));
    expect(positions[const Point(1, 2)]!.north, closeTo(5, 1e-9));
    expect(positions[const Point(1, 3)]!.east, closeTo(0, 1e-9));
  });

  test('Survey.totalLength sums survey shots but not cross sections', () {
    const survey = Survey(
      stretches: [
        MeasuredDistance(Point(1, 0), Point(1, 1), 5, 0, 0),
        MeasuredDistance(Point(1, 1), null, 2, 90, 0),
        MeasuredDistance(Point(1, 1), null, 3, 270, 0),
        MeasuredDistance(Point(1, 1), Point(1, 2), 7, 0, 0),
      ],
      referencePoints: [],
    );

    expect(survey.totalLength, 12);
  });

  group('equivalent stations', () {
    // 2.0 starts a new series at 1.1 and 3.0 one at 2.0, both with zero
    // length shots. 1.2 is measured back to where 1.0 is, but is not
    // equivalent to it.
    const survey = Survey(
      stretches: [
        MeasuredDistance(Point(1, 0), Point(1, 1), 5, 90, 0),
        MeasuredDistance(Point(1, 1), Point(1, 2), 5, 270, 0),
        MeasuredDistance(Point(1, 1), Point(2, 0), 0, 0, 0),
        MeasuredDistance(Point(2, 0), Point(2, 1), 3, 0, 0),
        MeasuredDistance(Point(2, 0), Point(3, 0), 0, 0, 0),
      ],
      referencePoints: [ReferencePoint(Point(1, 0), 0, 0, 0)],
    );

    test('map to the first station linked by zero length shots', () {
      expect(survey.equivalentStations, {
        const Point(1, 0): const Point(1, 0),
        const Point(1, 1): const Point(1, 1),
        const Point(1, 2): const Point(1, 2),
        const Point(2, 0): const Point(1, 1),
        const Point(2, 1): const Point(2, 1),
        const Point(3, 0): const Point(1, 1),
      });
    });

    test('are left out of the distinct stations after the first', () {
      expect(survey.distinctStations, {
        const Point(1, 0),
        const Point(1, 1),
        const Point(1, 2),
        const Point(2, 1),
      });
    });
  });

  group('Survey.lastUnreferencedStation', () {
    Point? station(
      List<MeasuredDistance> stretches, [
      List<Point> referenced = const [],
    ]) => Survey(
      stretches: stretches,
      referencePoints: [for (final p in referenced) ReferencePoint(p, 0, 0, 0)],
    ).lastUnreferencedStation;

    const series = [
      MeasuredDistance(Point(1, 0), Point(1, 1), 5, 0, 0),
      MeasuredDistance(Point(1, 1), null, 2, 90, 0),
      MeasuredDistance(Point(1, 1), Point(1, 2), 5, 0, 0),
    ];

    test('is null without measurements', () {
      expect(station([]), isNull);
    });

    test('is the station of the last stretch', () {
      expect(station(series), const Point(1, 2));
      // A backward shot's station is the one it is measured from
      expect(
        station(const [MeasuredDistance(Point(1, 2), Point(1, 1), 5, 0, 0)]),
        const Point(1, 2),
      );
    });

    test('goes back past stations with a reference point', () {
      expect(station(series, [const Point(1, 2)]), const Point(1, 1));
      expect(
        station(series, [const Point(1, 2), const Point(1, 1)]),
        const Point(1, 0),
      );
      expect(
        station(series, [
          const Point(1, 0),
          const Point(1, 1),
          const Point(1, 2),
        ]),
        isNull,
      );
    });

    test('counts equivalent stations as referenced', () {
      // 2.0 starts a new series at 1.1, so it is the same station
      final stretches = [
        ...series.take(1),
        const MeasuredDistance(Point(1, 1), Point(2, 0), 0, 0, 0),
      ];
      expect(station(stretches, [const Point(1, 1)]), const Point(1, 0));
    });
  });

  group('Survey.lastStation', () {
    Point? lastStation(
      List<MeasuredDistance> stretches, [
      List<ReferencePoint> referencePoints = const [],
    ]) => Survey(
      stretches: stretches,
      referencePoints: referencePoints,
    ).lastStation;

    test('is null for an empty survey', () {
      expect(lastStation([]), isNull);
    });

    test('is the last reference point without stretches', () {
      expect(
        lastStation([], [const ReferencePoint(Point(1, 0), 0, 0, 0)]),
        const Point(1, 0),
      );
    });

    test('is the station of the last stretch', () {
      expect(
        lastStation([
          const MeasuredDistance(Point(1, 0), Point(1, 1), 5, 0, 0),
          const MeasuredDistance(Point(1, 2), Point(1, 1), 5, 180, 0),
        ]),
        const Point(1, 2),
      );
    });

    test('is not affected by a branch listed before its parent series', () {
      // A section branching off at 1.1 is listed before the one reaching 1.1
      expect(
        lastStation([
          const MeasuredDistance(Point(1, 1), Point(2, 0), 0, 0, 0),
          const MeasuredDistance(Point(1, 0), Point(1, 1), 5, 90, 0),
        ]),
        const Point(1, 1),
      );
    });
  });

  group('Survey.nextSectionSeriesStart', () {
    Survey survey(List<MeasuredDistance> stretches) =>
        Survey(stretches: stretches, referencePoints: const []);

    // The rest of the cave: series 1 and 2, and 101, which another section
    // numbered from 100 took
    final others = survey(const [
      MeasuredDistance(Point(1, 0), Point(1, 1), 5, 0, 0),
      MeasuredDistance(Point(1, 1), Point(2, 0), 0, 0, 0),
      MeasuredDistance(Point(2, 0), Point(2, 1), 5, 0, 0),
      MeasuredDistance(Point(1, 1), Point(101, 0), 0, 0, 0),
    ]);

    test('is the first series without measurements', () {
      expect(survey([]).nextSectionSeriesStart(others, 50), const Point(50, 0));
    });

    test('skips series the cave uses', () {
      expect(survey([]).nextSectionSeriesStart(others, 2), const Point(3, 0));
      expect(
        survey([]).nextSectionSeriesStart(others, 101),
        const Point(102, 0),
      );
    });

    test('follows the highest series of the section', () {
      final section = survey(const [
        MeasuredDistance(Point(1, 1), Point(50, 0), 0, 0, 0),
        MeasuredDistance(Point(50, 0), Point(50, 1), 5, 0, 0),
        MeasuredDistance(Point(50, 1), Point(51, 0), 0, 0, 0),
      ]);
      expect(section.nextSectionSeriesStart(others, 50), const Point(52, 0));
    });

    test('skips a series another section took after the section', () {
      final section = survey(const [
        MeasuredDistance(Point(1, 1), Point(100, 0), 0, 0, 0),
      ]);
      expect(section.nextSectionSeriesStart(others, 100), const Point(102, 0));
    });

    test('does not go below the first series', () {
      final section = survey(const [
        MeasuredDistance(Point(1, 1), Point(3, 0), 0, 0, 0),
      ]);
      expect(section.nextSectionSeriesStart(others, 50), const Point(50, 0));
    });

    test('ignores stations of other sections it starts from or ties in to', () {
      final section = survey(const [
        MeasuredDistance(Point(2, 1), Point(50, 0), 0, 0, 0),
        MeasuredDistance(Point(50, 0), Point(101, 0), 5, 0, 0),
      ]);
      expect(section.nextSectionSeriesStart(others, 50), const Point(51, 0));
    });
  });

  group('comments', () {
    test('survive a JSON round trip', () {
      const stretch = MeasuredDistance(
        Point(1, 0),
        Point(1, 1),
        5,
        90,
        0,
        comment: 'Big hall',
      );
      const point = ReferencePoint(Point(1, 0), 1, 2, 3, comment: 'GPS');

      expect(MeasuredDistance.fromJson(stretch.toJson()).comment, 'Big hall');
      expect(ReferencePoint.fromJson(point.toJson()).comment, 'GPS');
    });

    test('are left out of the JSON when not set', () {
      const stretch = MeasuredDistance(Point(1, 0), Point(1, 1), 5, 90, 0);
      const point = ReferencePoint(Point(1, 0), 1, 2, 3);

      expect(stretch.toJson().containsKey('comment'), isFalse);
      expect(point.toJson().containsKey('comment'), isFalse);
    });

    test('are trimmed and removed when empty', () {
      const stretch = MeasuredDistance(
        Point(1, 0),
        Point(1, 1),
        5,
        90,
        0,
        comment: 'Big hall',
      );
      const point = ReferencePoint(Point(1, 0), 1, 2, 3, comment: 'GPS');

      expect(stretch.withComment('  Sump  ').comment, 'Sump');
      expect(stretch.withComment('  ').comment, isNull);
      expect(point.withComment('').comment, isNull);
    });

    test('are kept by copyWith', () {
      const stretch = MeasuredDistance(
        Point(1, 0),
        Point(1, 1),
        5,
        90,
        0,
        comment: 'Big hall',
      );
      const point = ReferencePoint(Point(1, 0), 1, 2, 3, comment: 'GPS');

      expect(stretch.copyWith(distance: 6).comment, 'Big hall');
      expect(point.copyWith(east: 4).comment, 'GPS');
    });
  });

  group('flipping', () {
    const series = Survey(
      stretches: [
        MeasuredDistance(Point(1, 0), Point(1, 1), 5, 90, 0),
        MeasuredDistance(Point(1, 1), null, 2, 0, 0),
        MeasuredDistance(Point(1, 1), Point(1, 2), 5, 90, 0),
        // Backward shot leading to 1.3
        MeasuredDistance(Point(1, 3), Point(1, 2), 5, 270, 0),
        MeasuredDistance(Point(1, 2), Point(2, 0), 5, 0, 0),
      ],
      referencePoints: [ReferencePoint(Point(1, 0), 0, 0, 0)],
    );

    List<bool> flips(Survey survey) => [
      for (final s in survey.stretches) s.flipped,
    ];

    test('flip turns around the shot leading to the station', () {
      expect(flips(series.flip(const Point(1, 3))), [
        false,
        false,
        false,
        true,
        false,
      ]);
      expect(
        flips(series.flip(const Point(1, 3)).flip(const Point(1, 3))),
        everyElement(isFalse),
      );
    });

    test('only a station a shot leads to can be flipped', () {
      expect(series.canFlip(const Point(1, 1)), isTrue);
      expect(series.canFlip(const Point(1, 0)), isFalse);
    });

    test('flip all turns around the following shots of the series', () {
      // 2.0 is in another series and keeps its direction
      expect(flips(series.flipAll(const Point(1, 2))), [
        false,
        false,
        true,
        true,
        false,
      ]);
    });

    test('flip all aligns the following shots with the first one', () {
      final mixed = series.flip(const Point(1, 3));
      expect(flips(mixed.flipAll(const Point(1, 2))), [
        false,
        false,
        true,
        true,
        false,
      ]);
      expect(
        flips(mixed.flipAll(const Point(1, 2)).flipAll(const Point(1, 2))),
        everyElement(isFalse),
      );
    });

    test('the flag survives JSON and edits and is left out when not set', () {
      const stretch = MeasuredDistance(
        Point(1, 0),
        Point(1, 1),
        5,
        90,
        0,
        flipped: true,
      );

      expect(MeasuredDistance.fromJson(stretch.toJson()).flipped, isTrue);
      expect(stretch.copyWith(distance: 6).flipped, isTrue);
      expect(stretch.withComment('Hall').flipped, isTrue);
      expect(
        stretch.copyWith(flipped: false).toJson().containsKey('flipped'),
        isFalse,
      );
    });
  });

  group('reversing shots', () {
    test('switches a survey shot between forward and backward', () {
      const forward = MeasuredDistance(Point(1, 0), Point(1, 1), 5, 90, 0);
      final backward = forward.reversed();
      expect(backward.from, const Point(1, 1));
      expect(backward.to, const Point(1, 0));
      expect(backward.isBackward, isTrue);
      expect(backward.reversed().isBackward, isFalse);
    });

    test('leaves a cross section unchanged', () {
      const crossSection = MeasuredDistance(Point(1, 2), null, 4, 90, 0);
      expect(crossSection.reversed(), same(crossSection));
    });
  });

  group('turning cross sections into survey shots', () {
    const crossSection = MeasuredDistance(
      Point(1, 2),
      null,
      4,
      90,
      0,
      comment: 'Hall',
    );

    test('leads to the next station', () {
      final shot = crossSection.toSurveyShot();
      expect(shot.from, const Point(1, 2));
      expect(shot.to, const Point(1, 3));
      expect(shot.distance, 4);
      expect(shot.comment, 'Hall');
    });

    test('makes a backward shot if asked', () {
      final shot = crossSection.toSurveyShot(backward: true);
      expect(shot.from, const Point(1, 3));
      expect(shot.to, const Point(1, 2));
      expect(shot.isBackward, isTrue);
    });

    test('leaves a survey shot unchanged', () {
      const shot = MeasuredDistance(Point(1, 0), Point(1, 1), 5, 90, 0);
      expect(shot.toSurveyShot(), same(shot));
    });
  });

  group('renumbering', () {
    List<String> ids(Survey survey) => [
      for (final s in survey.stretches) '${s.from} ${s.to ?? '-'}',
    ];

    test('continues the following rows from the station of the row', () {
      // A cross section at 1.1 was switched into the shot to 1.2, so the
      // following rows still use the old numbers
      const survey = Survey(
        stretches: [
          MeasuredDistance(Point(1, 0), Point(1, 1), 5, 90, 0),
          MeasuredDistance(Point(1, 1), Point(1, 2), 3, 0, 0),
          MeasuredDistance(Point(1, 1), null, 2, 0, 0),
          MeasuredDistance(Point(1, 1), Point(1, 2), 5, 90, 0),
          // Backward shot
          MeasuredDistance(Point(1, 3), Point(1, 2), 5, 270, 0),
        ],
        referencePoints: [],
      );

      expect(ids(survey.renumberFrom(1)), [
        '1.0 1.1',
        '1.1 1.2',
        '1.2 -',
        '1.2 1.3',
        '1.4 1.3',
      ]);
    });

    test('keeps branches and moves their start along', () {
      // The first shot was edited to lead to 1.2, the rows after it still
      // continue from 1.1
      const survey = Survey(
        stretches: [
          MeasuredDistance(Point(1, 0), Point(1, 2), 5, 90, 0),
          MeasuredDistance(Point(1, 1), Point(1, 2), 5, 90, 0),
          // Start Here: branch 2 starts at 1.2
          MeasuredDistance(Point(1, 2), Point(2, 0), 0, 0, 0),
          MeasuredDistance(Point(2, 0), Point(2, 1), 4, 0, 0),
          // Continue Here: series 1 goes on from 1.2
          MeasuredDistance(Point(1, 2), null, 0, 0, 0),
          MeasuredDistance(Point(1, 2), Point(1, 3), 6, 90, 0),
        ],
        referencePoints: [],
      );

      expect(ids(survey.renumberFrom(0)), [
        '1.0 1.2',
        '1.2 1.3',
        '1.3 2.0',
        '2.0 2.1',
        '1.3 -',
        '1.3 1.4',
      ]);
    });
  });

  group('renamed stations', () {
    const survey = Survey(
      stretches: [
        MeasuredDistance(Point(1, 0), Point(1, 1), 5, 90, 0),
        MeasuredDistance(Point(1, 1), Point(1, 2), 3, 0, 0),
        MeasuredDistance(Point(1, 2), Point(1, 3), 4, 0, 0),
      ],
      referencePoints: [],
    );

    test('follow renumbering', () {
      final renumbered = survey
          .updateStretchAt(
            0,
            survey.stretches[0].copyWith(to: const Point(1, 5)),
          )
          .renumberFrom(0);

      expect(survey.renamedStationsIn(renumbered), {
        const Point(1, 1): const Point(1, 5),
        const Point(1, 2): const Point(1, 6),
        const Point(1, 3): const Point(1, 7),
      });
    });

    test('leave out a station that rows give different IDs', () {
      // Only the second row is moved to start elsewhere; 1.1 is still there
      final edited = survey.updateStretchAt(
        1,
        survey.stretches[1].copyWith(from: const Point(1, 5)),
      );

      expect(survey.renamedStationsIn(edited), isEmpty);
    });

    test('are none when rows are inserted or removed', () {
      final inserted = survey.insertStretchAt(
        0,
        const MeasuredDistance(Point(2, 0), Point(2, 1), 1, 0, 0),
      );

      expect(survey.renamedStationsIn(inserted), isEmpty);
      expect(survey.renamedStationsIn(survey.removeStretchesAt({0})), isEmpty);
    });

    test('follow a renamed reference point', () {
      const fixed = Survey(
        stretches: [],
        referencePoints: [ReferencePoint(Point(1, 0), 0, 0, 0)],
      );
      const renamed = Survey(
        stretches: [],
        referencePoints: [ReferencePoint(Point(2, 0), 0, 0, 0)],
      );

      expect(fixed.renamedStationsIn(renamed), {
        const Point(1, 0): const Point(2, 0),
      });
    });
  });
}
