part of 'splash_lab_painter.dart';

// Source rectangles in the atlas and their positions in the 320 by 220 scene.
const _floor = _Sprite(Rect.fromLTWH(1, 1, 473, 240), Offset(42, 90));
const _frontStation = _Sprite(
  Rect.fromLTWH(289, 602, 124, 106),
  Offset(129, 143.5),
);
const _frontStationScreens = _Sprite(
  Rect.fromLTWH(511, 602, 40, 46),
  Offset(153, 148.5),
);
const _lecturer = _Sprite(Rect.fromLTWH(476, 1, 93, 195), Offset(250.5, 82));
const _lecturerArm = _Sprite(
  Rect.fromLTWH(553, 602, 46, 43),
  Offset(291, 100.5),
);
const _rearStations = _Sprite(
  Rect.fromLTWH(1, 433, 370, 167),
  Offset(67.5, 82),
);
const _rearStationsScreens = _Sprite(
  Rect.fromLTWH(1, 602, 286, 108),
  Offset(91.5, 86.5),
);
const _robot = _Sprite(Rect.fromLTWH(449, 433, 118, 127), Offset(130, 88.5));
const _robotEyes = _Sprite(Rect.fromLTWH(613, 602, 47, 21), Offset(148, 119.5));
const _robotTassel = _Sprite(
  Rect.fromLTWH(601, 602, 10, 34),
  Offset(177, 98.5),
);
const _shadows = _Sprite(Rect.fromLTWH(1, 243, 529, 188), Offset(31.5, 90));
const _student = _Sprite(Rect.fromLTWH(532, 243, 88, 180), Offset(31, 89.5));
const _studentArm = _Sprite(Rect.fromLTWH(469, 602, 40, 51), Offset(17, 96.5));
const _technician = _Sprite(
  Rect.fromLTWH(373, 433, 74, 158),
  Offset(136, 15.5),
);
const _technicianArm = _Sprite(
  Rect.fromLTWH(415, 602, 52, 51),
  Offset(167.5, 29.5),
);
