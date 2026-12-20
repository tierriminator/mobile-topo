import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:mobile_topo/controllers/selection_state.dart';
import 'package:mobile_topo/controllers/settings_controller.dart';
import 'package:mobile_topo/controllers/view_navigation.dart';
import 'package:mobile_topo/data/cave_repository.dart';
import 'package:mobile_topo/data/settings_repository.dart';
import 'package:mobile_topo/l10n/app_localizations.dart';
import 'package:mobile_topo/models/cave.dart';
import 'package:mobile_topo/models/coordinate_system.dart';
import 'package:mobile_topo/models/settings.dart';
import 'package:mobile_topo/models/survey.dart';
import 'package:mobile_topo/models/trip.dart';
import 'package:mobile_topo/views/cave_page.dart';
import 'package:mobile_topo/views/explorer_view.dart';
import 'package:mobile_topo/views/section_page.dart';

import 'pocket_topo_file_test.dart' show TopWriter, topFile;

/// A picked file held in memory
final class _MemoryFile extends PlatformFile {
  @override
  final String name;
  final Uint8List bytes;

  _MemoryFile(this.name, this.bytes);

  @override
  Uri get uri => Uri.parse('memory:$name');

  @override
  get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => bytes.length;

  @override
  Future<int?> length() async => bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => bytes;

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(bytes);
}

/// Picker that returns fixed files
class _FakeFilePicker extends FilePickerPlatform {
  final List<PlatformFile> files;

  _FakeFilePicker(this.files);

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => files;
}

/// Repository holding a single cave in memory, replaced on every save
class _SingleCaveRepository implements CaveRepository {
  Cave cave;
  var saveCount = 0;

  _SingleCaveRepository(this.cave);

  @override
  Future<List<CaveSummary>> listCaves() async => [
    CaveSummary(
      id: cave.id,
      name: cave.name,
      createdAt: cave.createdAt,
      modifiedAt: cave.modifiedAt,
      sectionCount: cave.allSections.length,
    ),
  ];

  @override
  Future<Cave?> getCave(String caveId) async => cave;

  @override
  Future<void> saveCave(Cave cave) async {
    this.cave = cave;
    saveCount++;
  }

  final savedSections = <Section>[];

  @override
  Future<void> saveSection(String caveId, Section section) async =>
      savedSections.add(section);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoopSettingsRepository extends SettingsRepository {}

void main() {
  final now = DateTime.now();
  final existingTrip = Trip(id: 'existing', date: now, createdAt: now);

  late SelectionState selection;
  late ViewNavigation navigation;

  Future<_SingleCaveRepository> pumpExplorer(
    WidgetTester tester,
    List<PlatformFile> picked, {
    SettingsController? settings,
  }) async {
    selection = SelectionState();
    navigation = ViewNavigation();
    FilePickerPlatform.instance = _FakeFilePicker(picked);
    final repository = _SingleCaveRepository(
      Cave(
        id: 'cave',
        name: 'Cave',
        sections: [
          Section(
            id: 's',
            name: 'Section',
            survey: const Survey(stretches: [], referencePoints: []),
            createdAt: now,
            modifiedAt: now,
          ),
        ],
        trips: [existingTrip],
        createdAt: now,
        modifiedAt: now,
      ),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: selection),
          ChangeNotifierProvider.value(value: navigation),
          ChangeNotifierProvider.value(value: settings ?? SettingsController()),
          Provider<CaveRepository>.value(value: repository),
          Provider<SettingsRepository>.value(value: _NoopSettingsRepository()),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: ExplorerView()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repository;
  }

  /// Expands the cave, which shows its sections
  Future<void> expandCave(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.chevron_right).first);
    await tester.pumpAndSettle();
  }

  Future<void> importFromMenu(WidgetTester tester) async {
    await expandCave(tester);
    await tester.tap(find.byTooltip('Add Section'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import PocketTopo Files'));
    await tester.pumpAndSettle();
  }

  testWidgets('imports a file as a new section with its trips', (tester) async {
    final bytes = topFile(
      tripCount: 1,
      trips: (w) => w.trip(DateTime(2009, 7, 14), comment: 'Entrance'),
      shotCount: 3,
      shots: (w) {
        w.shot(
          TopWriter.majorMinor(1, 0),
          TopWriter.majorMinor(1, 1),
          5000,
          0,
          0,
          trip: 0,
        );
        w.shot(
          TopWriter.majorMinor(1, 1),
          TopWriter.undefined,
          1000,
          0,
          0,
          trip: 0,
        );
        w.shot(TopWriter.undefined, TopWriter.undefined, 1000, 0, 0);
      },
    );
    final repository = await pumpExplorer(tester, [
      _MemoryFile('Hoelloch.TOP', bytes),
    ]);

    await importFromMenu(tester);

    final cave = repository.cave;
    expect(cave.sections.map((s) => s.name), ['Section', 'Hoelloch']);
    final imported = cave.sections.last;
    expect(imported.survey.stretches, hasLength(2));

    final [existing, trip] = cave.trips;
    expect(existing, same(existingTrip));
    expect(trip.comment, 'Entrance');
    expect(
      imported.survey.stretches.map((s) => s.tripId),
      everyElement(trip.id),
    );
    // The imported trip is older, so the existing one stays active
    expect(cave.activeTrip, same(existingTrip));

    expect(find.text('Hoelloch'), findsOneWidget);
    expect(
      find.text('1 measurement belongs to no station and was left out.'),
      findsOneWidget,
    );
  });

  testWidgets('imports several files, sharing their common trip', (
    tester,
  ) async {
    Uint8List fileFrom(int series) => topFile(
      tripCount: 1,
      trips: (w) => w.trip(DateTime(2009, 7, 14, 9 + series), comment: 'Anna'),
      shotCount: 1,
      shots: (w) => w.shot(
        TopWriter.majorMinor(series, 0),
        TopWriter.majorMinor(series, 1),
        5000,
        0,
        0,
        trip: 0,
      ),
    );
    final repository = await pumpExplorer(tester, [
      _MemoryFile('b.top', fileFrom(2)),
      _MemoryFile('notes.txt', Uint8List.fromList([1, 2, 3, 4])),
      _MemoryFile('a.top', fileFrom(1)),
    ]);

    await importFromMenu(tester);

    final cave = repository.cave;
    expect(repository.saveCount, 1);
    expect(cave.sections.map((s) => s.name), ['Section', 'a', 'b']);
    final [_, trip] = cave.trips;
    expect(trip.comment, 'Anna');
    expect(
      [for (final s in cave.sections.skip(1)) s.survey.stretches.single.tripId],
      [trip.id, trip.id],
    );
    expect(
      find.text('notes.txt could not be imported: Not a PocketTopo file'),
      findsOneWidget,
    );
  });

  testWidgets('reports files that cannot be read and imports nothing', (
    tester,
  ) async {
    final repository = await pumpExplorer(tester, [
      _MemoryFile('notes.txt', Uint8List.fromList([1, 2, 3, 4])),
    ]);

    await importFromMenu(tester);

    expect(repository.saveCount, 0);
    expect(
      find.textContaining('notes.txt could not be imported'),
      findsOneWidget,
    );
  });

  testWidgets('cancelling the picker imports nothing', (tester) async {
    final repository = await pumpExplorer(tester, []);

    await importFromMenu(tester);

    expect(repository.saveCount, 0);
    expect(find.byType(SnackBar), findsNothing);
  });

  group('cave row', () {
    testWidgets('the info button opens the cave page, which renames it', (
      tester,
    ) async {
      final repository = await pumpExplorer(tester, []);

      await tester.tap(find.byTooltip('Cave overview'));
      await tester.pumpAndSettle();
      expect(find.byType(CavePage), findsOneWidget);

      await tester.tap(find.byIcon(Icons.edit));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(TextField),
        ),
        'Hölloch',
      );
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(repository.cave.name, 'Hölloch');
      expect(find.text('Hölloch'), findsOneWidget);
    });

    testWidgets('the cave page leads to the reference points of a section', (
      tester,
    ) async {
      await pumpExplorer(tester, []);
      await tester.tap(find.byTooltip('Cave overview'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Reference points'));
      await tester.pumpAndSettle();

      expect(find.byType(CavePage), findsNothing);
      expect(selection.selectedSection?.id, 's');
      expect(navigation.takeReferencePoints(), isNotNull);
    });

    testWidgets('a new cave starts with the default coordinate system', (
      tester,
    ) async {
      final repository = await pumpExplorer(
        tester,
        [],
        settings: SettingsController(
          const Settings(defaultCoordinateSystem: Utm(33)),
        ),
      );
      await tester.tap(find.byTooltip('Add new'));
      await tester.pumpAndSettle();

      expect(repository.cave.id, isNot('cave'));
      expect(repository.cave.coordinateSystem, const Utm(33));
    });

    testWidgets('a new cave opens its page, editing the name', (tester) async {
      final repository = await pumpExplorer(tester, []);
      await tester.tap(find.byTooltip('Add new'));
      await tester.pumpAndSettle();

      expect(find.byType(CavePage), findsOneWidget);
      expect(repository.cave.name, 'New Cave');
      final field = find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(TextField),
      );
      final controller = tester.widget<TextField>(field).controller!;
      expect(controller.text, 'New Cave');
      expect(
        controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 8),
      );

      await tester.enterText(field, 'Hölloch');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(repository.cave.name, 'Hölloch');
      expect(find.text('Hölloch'), findsOneWidget);
    });

    testWidgets('tapping the cave expands and collapses it', (tester) async {
      await pumpExplorer(tester, []);
      expect(find.text('Section'), findsNothing);

      await tester.tap(find.text('Cave'));
      await tester.pumpAndSettle();

      expect(find.text('Sections'), findsOneWidget);
      expect(find.text('Section'), findsOneWidget);
      expect(find.text('Trips'), findsOneWidget);
      expect(find.byType(CavePage), findsNothing);

      await tester.tap(find.text('Cave'));
      await tester.pumpAndSettle();
      expect(find.text('Sections'), findsNothing);
    });

    testWidgets('the cave row has no menu, its page exports and deletes', (
      tester,
    ) async {
      await pumpExplorer(tester, []);
      expect(find.byIcon(Icons.more_vert), findsNothing);

      await tester.tap(find.byTooltip('Cave overview'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Delete'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Export'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    });

    testWidgets('tapping the sections node collapses and expands it', (
      tester,
    ) async {
      await pumpExplorer(tester, []);
      await expandCave(tester);

      await tester.tap(find.text('Sections'));
      await tester.pumpAndSettle();
      expect(find.text('Section'), findsNothing);

      await tester.tap(find.text('Sections'));
      await tester.pumpAndSettle();
      expect(find.text('Section'), findsOneWidget);
    });

    testWidgets('the sections node adds an empty section', (tester) async {
      final repository = await pumpExplorer(tester, []);
      await expandCave(tester);
      await tester.tap(find.byTooltip('Add Section'));
      await tester.pumpAndSettle();
      expect(find.text('Import PocketTopo Files'), findsOneWidget);

      await tester.tap(find.text('New Section'));
      await tester.pumpAndSettle();

      expect(repository.cave.sections.map((s) => s.name), [
        'Section',
        'New Section',
      ]);
      // Its page opens, editing the name
      expect(find.byType(SectionPage), findsOneWidget);
      final field = find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(field).controller!.text, 'New Section');

      await tester.enterText(field, 'Main passage');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(repository.savedSections.single.name, 'Main passage');
      expect(find.text('Main passage'), findsOneWidget);
    });
  });

  group('section row', () {
    Future<void> openSection(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.chevron_right).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Section'));
      await tester.pumpAndSettle();
    }

    testWidgets('tapping the section opens its page without selecting it', (
      tester,
    ) async {
      await pumpExplorer(tester, []);
      await openSection(tester);

      expect(find.byType(SectionPage), findsOneWidget);
      expect(selection.selectedSection, isNull);
    });

    testWidgets('the section row has no menu, its page has the actions', (
      tester,
    ) async {
      await pumpExplorer(tester, []);
      await expandCave(tester);
      expect(find.byIcon(Icons.more_vert), findsNothing);

      await tester.tap(find.text('Section'));
      await tester.pumpAndSettle();
      expect(find.text('Export'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    });

    testWidgets('the section page opens the section', (tester) async {
      await pumpExplorer(tester, []);
      await openSection(tester);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byType(SectionPage), findsNothing);
      expect(selection.selectedSection?.id, 's');
    });

    Future<void> rename(WidgetTester tester, String name) async {
      await tester.tap(find.byIcon(Icons.edit));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(TextField),
        ),
        name,
      );
    }

    testWidgets('the section page renames the section', (tester) async {
      final repository = await pumpExplorer(tester, []);
      await openSection(tester);
      await rename(tester, 'Main passage');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.text('Main passage'), findsOneWidget);
      expect(repository.savedSections.single.name, 'Main passage');
    });

    testWidgets('renaming the open section renames it in the other views', (
      tester,
    ) async {
      final repository = await pumpExplorer(tester, []);
      await openSection(tester);
      await rename(tester, 'Main passage');
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(selection.selectedSection?.name, 'Main passage');
      expect(find.text('Main passage'), findsOneWidget);
      expect(repository.savedSections.single.name, 'Main passage');
    });
  });
}
