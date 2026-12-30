import 'package:flutter/painting.dart';

// m3 expressive shape scale
const double rXs = 4;
const double rSm = 12;
const double rMd = 20;
const double rLg = 28;
const double rXl = 36;
const double rFull = 999;

BorderRadius groupedRadius(int slot, int count, {bool lifted = false}) {
  const outer = Radius.circular(rMd);
  const inner = Radius.circular(rXs);
  return BorderRadius.vertical(
    top: lifted || slot <= 0 ? outer : inner,
    bottom: lifted || slot < 0 || slot == count - 1 ? outer : inner,
  );
}
