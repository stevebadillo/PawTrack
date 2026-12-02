import 'package:flutter_test/flutter_test.dart';
import 'package:pawtrack/services/breed_name_localizer.dart';

void main() {
  test('traduce etiquetas conocidas usando id o nombre', () {
    expect(
      BreedNameLocalizer.spanishName(
        id: 'german-shepherd',
        name: 'German shepherd',
      ),
      'Pastor alemán',
    );
    expect(
      BreedNameLocalizer.spanishName(id: '', name: 'Golden retriever'),
      'Golden retriever',
    );
    expect(
      BreedNameLocalizer.spanishName(id: 'dalmatian', name: 'Dalmatian'),
      'Dálmata',
    );
  });

  test('conserva etiquetas desconocidas', () {
    expect(
      BreedNameLocalizer.spanishName(
          id: 'unknown-breed', name: 'Unknown breed'),
      'Unknown breed',
    );
  });

  test('normaliza guiones, guiones bajos y espacios en los identificadores',
      () {
    expect(
      BreedNameLocalizer.spanishName(
        id: 'black-and-tan-coonhound',
        name: '',
      ),
      'Coonhound negro y fuego',
    );
    expect(
      BreedNameLocalizer.spanishName(id: 'shih_tzu', name: ''),
      'Shih Tzu',
    );
    expect(
      BreedNameLocalizer.spanishName(id: '', name: '  DALMATIAN  '),
      'Dálmata',
    );
  });
}
