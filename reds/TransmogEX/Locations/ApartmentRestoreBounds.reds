module TransmogEX.Locations

// Stock 2.51 trigger footprints used to reconcile a restored player before
// district notifications begin. Bounds come from the cooked outlines and
// instance transforms recorded in docs/evidence/rust-cutover-probe.md.
private abstract class ApartmentRestoreBounds {
  public static func Get(position: Vector4) -> CName {
    if position.X >= -1389.1194 && position.X <= -1374.7421
      && position.Y >= 1261.7317 && position.Y <= 1279.3595
      && position.Z >= 122.1823 && position.Z <= 126.5691
      && ApartmentRestoreBounds.Contains(position, [
        new Vector2(-1374.7421, 1278.2279),
        new Vector2(-1387.6761, 1279.3595),
        new Vector2(-1389.1194, 1262.8633),
        new Vector2(-1376.1853, 1261.7317)
      ]) {
      return n"H10";
    }
    if position.X >= -1513.7599 && position.X <= -1500.4853
      && position.Y >= 2224.1736 && position.Y <= 2236.8908
      && position.Z >= 22.0854 && position.Z <= 25.9967
      && ApartmentRestoreBounds.Contains(position, [
        new Vector2(-1507.7700, 2224.1736),
        new Vector2(-1500.4853, 2229.3737),
        new Vector2(-1505.7615, 2236.8908),
        new Vector2(-1510.3589, 2233.7122),
        new Vector2(-1511.1550, 2234.4141),
        new Vector2(-1513.7599, 2232.8107)
      ]) {
      return n"Northside";
    }
    if position.X >= -790.9929 && position.X <= -778.1849
      && position.Y >= 965.3562 && position.Y <= 990.8795
      && position.Z >= 27.2366 && position.Z <= 32.2722
      && ApartmentRestoreBounds.Contains(position, [
        new Vector2(-782.3003, 990.8795),
        new Vector2(-790.9929, 988.9104),
        new Vector2(-788.5348, 965.3562),
        new Vector2(-782.0124, 966.3410),
        new Vector2(-778.1849, 970.3302),
        new Vector2(-778.6902, 973.5093),
        new Vector2(-782.9241, 972.8877),
        new Vector2(-783.5551, 977.3535),
        new Vector2(-784.0647, 980.4275),
        new Vector2(-780.3084, 980.9067)
      ]) {
      return n"Japantown";
    }
    if position.X >= -1538.2145 && position.X <= -1515.0953
      && position.Y >= -986.7780 && position.Y <= -966.2394
      && position.Z >= 85.7429 && position.Z <= 96.8386
      && ApartmentRestoreBounds.Contains(position, [
        new Vector2(-1515.0953, -966.5328),
        new Vector2(-1522.2651, -966.4414),
        new Vector2(-1522.2157, -968.3145),
        new Vector2(-1528.2746, -968.3353),
        new Vector2(-1528.4241, -966.3629),
        new Vector2(-1538.1203, -966.2394),
        new Vector2(-1538.2145, -986.4181),
        new Vector2(-1515.4955, -986.7780)
      ]) {
      return n"Glen";
    }
    if position.X >= -1624.1197 && position.X <= -1596.6025
      && position.Y >= 347.9490 && position.Y <= 360.6639
      && position.Z >= 48.0789 && position.Z <= 55.4127
      && ApartmentRestoreBounds.Contains(position, [
        new Vector2(-1597.3643, 360.4649),
        new Vector2(-1621.3978, 360.6639),
        new Vector2(-1621.3282, 357.5419),
        new Vector2(-1624.1197, 357.3129),
        new Vector2(-1624.0992, 352.2098),
        new Vector2(-1617.2890, 352.0824),
        new Vector2(-1617.1859, 350.0102),
        new Vector2(-1608.4543, 347.9490),
        new Vector2(-1600.6539, 348.3543),
        new Vector2(-1596.6025, 353.8003)
      ]) {
      return n"CorpoPlaza";
    }
    return n"";
  }

  // A half-open ray crossing counts shared vertices once and skips edges
  // parallel to the ray. The caller checks the vertical span first.
  private static func Contains(position: Vector4, outline: array<Vector2>) -> Bool {
    let inside = false;
    let previous = outline[ArraySize(outline) - 1];
    for current in outline {
      if NotEquals(current.Y > position.Y, previous.Y > position.Y)
        && position.X < current.X + (previous.X - current.X) * (position.Y - current.Y) / (previous.Y - current.Y) {
        inside = !inside;
      }
      previous = current;
    }
    return inside;
  }
}
