import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_topo/data/section_file.dart';
import 'package:mobile_topo/models/survey.dart';

void main() {
  final day = DateTime.utc(2026, 3, 1);

  SectionFile file({int? firstSeries}) => SectionFile(
        id: 's',
        name: 'Section',
        createdAt: day,
        modifiedAt: day,
        survey: const Survey(stretches: [], referencePoints: []),
        firstSeries: firstSeries,
      );

  test('keeps the first series', () {
    final json = file(firstSeries: 100).toJson();
    expect(json['firstSeries'], 100);
    expect(SectionFile.fromJson(json).firstSeries, 100);
  });

  test('leaves out a first series not set', () {
    final json = file().toJson();
    expect(json.containsKey('firstSeries'), isFalse);
    expect(SectionFile.fromJson(json).firstSeries, isNull);
  });
}
