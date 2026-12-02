import '../api/models.dart';

/// Where someone stands on a pitch that lies on its side: x and y from 0 to 1, with the goals left and right.
typedef Spot = ({double x, double y, String position});

const _half = <String, List<Spot>>{
  '5v5': [
    (x: .07, y: .5, position: 'goalkeeper'),
    (x: .19, y: .25, position: 'defender'),
    (x: .19, y: .75, position: 'defender'),
    (x: .31, y: .5, position: 'midfielder'),
    (x: .42, y: .3, position: 'forward'),
  ],
  '7v7': [
    (x: .07, y: .5, position: 'goalkeeper'),
    (x: .185, y: .2, position: 'defender'),
    (x: .185, y: .5, position: 'defender'),
    (x: .185, y: .8, position: 'defender'),
    (x: .315, y: .33, position: 'midfielder'),
    (x: .315, y: .67, position: 'midfielder'),
    (x: .43, y: .5, position: 'forward'),
  ],
  '11v11': [
    (x: .055, y: .5, position: 'goalkeeper'),
    (x: .17, y: .14, position: 'defender'),
    (x: .17, y: .38, position: 'defender'),
    (x: .17, y: .62, position: 'defender'),
    (x: .17, y: .86, position: 'defender'),
    (x: .3, y: .14, position: 'midfielder'),
    (x: .3, y: .38, position: 'midfielder'),
    (x: .3, y: .62, position: 'midfielder'),
    (x: .3, y: .86, position: 'midfielder'),
    (x: .42, y: .32, position: 'forward'),
    (x: .42, y: .68, position: 'forward'),
  ],
};

/// The places on the pitch for both teams: first the left one, then the right one.
List<Spot> spotsFor(String format) {
  final half = _half[format]!;
  return [...half, for (final s in half) (x: 1 - s.x, y: 1 - s.y, position: s.position)];
}

/// Puts players on the pitch: an entry for every spot, then for every place on the bench (null is free).
/// Players get a spot that fits their position if there is one, in the order they joined, so nobody moves when
/// someone else joins. It is only a picture: the server doesn't know
/// about spots, and the teams are picked at the pitch.
List<RosterPlayer?> lineUp(String format, List<RosterPlayer> players, int places) {
  final spots = spotsFor(format);
  final result = List<RosterPlayer?>.filled(places, null);
  final team = spots.length ~/ 2;

  // The teams fill up evenly
  int? freeSpot(bool Function(Spot) fits) {
    int count(int from) => result.getRange(from, from + team).nonNulls.length;
    final order = count(0) <= count(team) ? [0, team] : [team, 0];
    for (final from in order) {
      for (var i = from; i < from + team; i++) {
        if (result[i] == null && fits(spots[i])) return i;
      }
    }
    return null;
  }

  for (final p in players.take(places)) {
    final i = freeSpot((s) => s.position == p.position) ??
        freeSpot((s) => s.position != 'goalkeeper') ??
        freeSpot((_) => true) ??
        result.indexOf(null, spots.length);
    result[i] = p;
  }
  return result;
}
