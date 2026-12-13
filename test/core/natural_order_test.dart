import 'package:exiftool_ui/core/natural_order.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<String> sorted(List<String> names) => names..sort(compareFileNames);

  test('orders numbers by their value, as file managers do', () {
    expect(sorted(['IMG_10.jpg', 'IMG_2.jpg', 'IMG_1.jpg']), ['IMG_1.jpg', 'IMG_2.jpg', 'IMG_10.jpg']);
    expect(sorted(['DSC_9999.jpg', 'DSC_10000.jpg']), ['DSC_9999.jpg', 'DSC_10000.jpg']);
    expect(sorted(['20240115_103000-10.jpg', '20240115_103000-2.jpg', '20240115_103000.jpg']), [
      '20240115_103000.jpg',
      '20240115_103000-2.jpg',
      '20240115_103000-10.jpg',
    ]);
  });

  test('letter case does not decide the order', () {
    expect(sorted(['b.jpg', 'A.jpg', 'c.jpg']), ['A.jpg', 'b.jpg', 'c.jpg']);
    expect(compareNamesNatural('IMG_1.JPG', 'img_1.jpg'), isNot(0));
  });

  test('digits come before letters where they differ', () {
    // `1a` against `aa`: the run of digits and the run of letters are not both numbers.
    expect(sorted(['a1.jpg', '1a.jpg']), ['1a.jpg', 'a1.jpg']);
  });

  test('a longer name with the same start comes after the shorter one', () {
    expect(sorted(['IMG_1.jpg.bak', 'IMG_1.jpg']), ['IMG_1.jpg', 'IMG_1.jpg.bak']);
  });

  test('Chinese names are ordered by their characters', () {
    expect(sorted(['照片10.jpg', '照片2.jpg']), ['照片2.jpg', '照片10.jpg']);
  });

  group('compareFileNames', () {
    List<String> fileSorted(List<String> names) => names..sort(compareFileNames);

    test('the plain name comes before the numbered ones ExifTool adds', () {
      expect(fileSorted(['20240115_103000-10.jpg', '20240115_103000-2.jpg', '20240115_103000.jpg']), [
        '20240115_103000.jpg',
        '20240115_103000-2.jpg',
        '20240115_103000-10.jpg',
      ]);
    });

    test('the extension only decides between equal names', () {
      expect(fileSorted(['a.txt', 'a.jpg']), ['a.jpg', 'a.txt']);
      expect(fileSorted(['b.jpg', 'a.txt']), ['a.txt', 'b.jpg']);
    });

    test('a name without an extension is fine', () {
      expect(fileSorted(['noext', 'IMG_1']), ['IMG_1', 'noext']);
      expect(compareFileNames('same', 'same'), 0);
    });
  });
}
