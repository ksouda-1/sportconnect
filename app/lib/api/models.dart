// The data the API returns, as Dart classes. Times are UTC; util/format.dart shows them in Istanbul time.

const positions = ['goalkeeper', 'defender', 'midfielder', 'forward'];
const skillLevels = ['beginner', 'intermediate', 'advanced'];
const formats = ['5v5', '7v7', '11v11'];

/// Players per format (min is a hint only). Mirrors backend/src/services/matches.js.
const formatCapacity = {'5v5': (8, 12), '7v7': (12, 16), '11v11': (18, 24)};

typedef Json = Map<String, dynamic>;

class Campus {
  Campus(this.id, this.name);
  static Campus? fromJson(Json? j) => j == null ? null : Campus(j['university_id'], j['university_name'] ?? '');
  final String? id;
  final String name;
}

/// A player. [email] and [eduEmail] are only there for the logged-in user's own profile.
class Profile {
  Profile.fromJson(Json j)
      : id = j['id'],
        fullName = j['full_name'],
        district = j['district'],
        position = j['position'],
        skillLevel = j['skill_level'],
        campus = Campus.fromJson(j['campus']),
        memberSince = DateTime.parse(j['member_since']),
        reliability = Reliability.fromJson(j['reliability']),
        email = j['email'],
        eduEmail = j['edu_email'];

  final String id;
  final String fullName;
  final String? district;
  final String? position;
  final String? skillLevel;
  final Campus? campus;
  final DateTime memberSince;
  final Reliability reliability;
  final String? email;
  final String? eduEmail;
}

/// How much others can count on a player. Worked out by backend/src/services/ratings.js.
class Reliability {
  Reliability.fromJson(Json j)
      : score = j['score'],
        isNew = j['is_new'],
        ratedMatches = j['rated_matches'],
        noShows = j['no_shows'];

  /// 1.0 to 5.0; everyone starts at 4.0
  final num score;

  /// Too few rated matches to say much.
  final bool isNew;
  final int ratedMatches;
  final int noShows;
}

/// What a player can say next to the stars. "no_show" is a tag too, but without stars.
const ratingTags = ['on_time', 'good_sportsmanship', 'rough_play'];

class Rating {
  const Rating(this.score, [this.tag]);
  const Rating.noShow() : this(null, 'no_show');
  final int? score;
  final String? tag;

  bool get isNoShow => tag == 'no_show';
}

/// The ratings of a match, as far as the logged-in player can see them.
class MatchRatings {
  MatchRatings.fromJson(Json j)
      : isOpen = j['status'] == 'open',
        closesAt = DateTime.parse(j['closes_at']),
        players = (j['players'] as List).cast<String>(),
        given = {for (final r in j['given'] as List) r['player_id']: Rating(r['score'], r['tag'])},
        received = j['received'] == null
            ? null
            : (
                count: j['received']['count'],
                average: j['received']['average'],
                tags: (j['received']['tags'] as Json).cast<String, int>(),
              ),
        noShows = (j['no_shows'] as List).cast<String>();

  final bool isOpen;
  final DateTime closesAt;

  /// The ids of the players this player can rate.
  final List<String> players;

  /// Player id → the rating this player gave
  final Map<String, Rating> given;

  /// Null until the ratings are revealed.
  final ({int count, num? average, Map<String, int> tags})? received;
  final List<String> noShows;
}

class Venue {
  Venue.fromJson(Json j)
      : id = j['id'],
        name = j['name'],
        district = j['district'],
        address = j['address'],
        pitchType = j['pitch_type'],
        formats = (j['formats'] as List).cast<String>(),
        pricePerHour = j['base_price_per_hour'],
        openHour = j['open_hour'],
        closeHour = j['close_hour'],
        phone = j['phone'],
        isEstimate = j['is_estimate'] ?? false,
        photoUrl = j['photo_url'],
        photoCredit = j['photo_credit'];

  final String id;
  final String name;
  final String district;
  final String? address;
  final String? pitchType;
  final List<String> formats;
  final num pricePerHour;
  final int openHour;
  final int closeHour;
  final String? phone;

  /// The price and formats are our guess; the venue doesn't publish them.
  final bool isEstimate;
  final String? photoUrl;
  final String? photoCredit;
}

/// The districts that have pitches, for filters.
List<String> districtsOf(List<Venue> venues) => {for (final v in venues) v.district}.toList()..sort();

class Slot {
  Slot.fromJson(Json j)
      : id = j['id'],
        start = DateTime.parse(j['start_time']),
        end = DateTime.parse(j['end_time']),
        price = j['price'],
        status = j['status'],
        matchId = j['match']?['id'],
        playerCount = j['match']?['player_count'],
        maxPlayers = j['match']?['max_players'];

  final String id;
  final DateTime start;
  final DateTime end;
  final num price;

  /// open, booked, maintenance or past
  final String status;

  /// The match on this slot, when it is booked.
  final String? matchId;
  final int? playerCount;
  final int? maxPlayers;
}

class RosterPlayer {
  RosterPlayer.fromJson(Json j)
      : id = j['id'],
        fullName = j['full_name'],
        position = j['position'],
        skillLevel = j['skill_level'],
        isHost = j['is_host'] ?? false;

  final String id;
  final String fullName;
  final String? position;
  final String? skillLevel;
  final bool isHost;
}

class Match {
  Match.fromJson(Json j)
      : id = j['id'],
        format = j['format'],
        status = j['status'],
        hasStarted = j['has_started'],
        start = DateTime.parse(j['start_time']),
        end = DateTime.parse(j['end_time']),
        skillLevel = j['skill_level'],
        description = j['description'],
        isCampusOnly = j['is_campus_only'],
        campus = Campus.fromJson(j['campus']),
        playerCount = j['player_count'],
        minPlayers = j['min_players'],
        maxPlayers = j['max_players'],
        price = j['price'],
        pricePerPlayer = j['price_per_player'],
        hostId = j['host']?['id'],
        hostName = j['host']?['full_name'],
        venueId = j['venue']['id'],
        venueName = j['venue']['name'],
        district = j['venue']['district'],
        address = j['venue']['address'],
        pitchType = j['venue']['pitch_type'],
        phone = j['venue']['phone'],
        isEstimate = j['venue']['is_estimate'] ?? false,
        photoUrl = j['venue']['photo_url'],
        photoCredit = j['venue']['photo_credit'],
        toRate = j['to_rate'] ?? false,
        players = [for (final p in (j['players'] as List? ?? [])) RosterPlayer.fromJson(p)];

  final String id;
  final String? photoUrl;
  final String? photoCredit;
  final String format;

  /// open, full, cancelled or completed
  final String status;
  final bool hasStarted;
  final DateTime start;
  final DateTime end;
  final String? skillLevel;
  final String? description;
  final bool isCampusOnly;
  final Campus? campus;
  final int playerCount;
  final int minPlayers;
  final int maxPlayers;
  final num price;
  final num pricePerPlayer;
  final String? hostId;
  final String? hostName;
  final String venueId;
  final String venueName;
  final String district;
  final String? address;
  final String? pitchType;
  final String? phone;

  /// The venue doesn't publish its price; this one is our guess.
  final bool isEstimate;

  /// There is still someone to rate. Only filled in by the list of one's own matches.
  final bool toRate;

  /// Only filled in by the match details call.
  final List<RosterPlayer> players;

  int get spotsLeft => maxPlayers > playerCount ? maxPlayers - playerCount : 0;

  /// Not started, played or cancelled yet.
  bool get isUpcoming => !hasStarted && (status == 'open' || status == 'full');

  /// What the given user can do with this match. The server checks all of this again.
  MatchAction actionFor(Profile? user) {
    if (status == 'cancelled') return MatchAction.cancelled;
    if (status == 'completed') {
      if (user == null || !players.any((p) => p.id == user.id)) return MatchAction.completed;
      // Players have 24 hours to rate each other
      return DateTime.now().isBefore(end.add(const Duration(hours: 24))) ? MatchAction.rate : MatchAction.seeRatings;
    }
    if (hasStarted) return MatchAction.started;
    if (user != null && user.id == hostId) return MatchAction.cancel;
    if (user != null && players.any((p) => p.id == user.id)) return MatchAction.leave;
    if (status == 'full') return MatchAction.full;
    if (user == null) return MatchAction.logIn;
    if (isCampusOnly && user.campus == null) return MatchAction.verifyFirst;
    if (isCampusOnly && user.campus!.id != campus?.id) return MatchAction.otherCampus;
    return MatchAction.join;
  }
}

enum MatchAction { join, leave, cancel, logIn, verifyFirst, otherCampus, full, started, completed, cancelled, rate, seeRatings }

class MatchFilters {
  const MatchFilters({this.district, this.format, this.date, this.hasSpace = false, this.campusOnly = false});

  final String? district;
  final String? format;

  /// YYYY-MM-DD, a calendar day in Istanbul
  final String? date;
  final bool hasSpace;
  final bool campusOnly;

  bool get isEmpty => district == null && format == null && date == null && !hasSpace && !campusOnly;

  Map<String, String?> toQuery() => {
        'district': district,
        'format': format,
        'date': date,
        'has_space': hasSpace ? 'true' : null,
        'campus_only': campusOnly ? 'true' : null,
      };
}

class AppNotification {
  AppNotification.fromJson(Json j)
      : id = j['id'],
        type = j['type'],
        matchId = j['payload']['match_id'],
        venueName = j['payload']['venue_name'] ?? '',
        matchStart = DateTime.parse(j['payload']['start_time']),
        playerName = j['payload']['player_name'] ?? '',
        late = j['payload']['late'] ?? false,
        isRead = j['read_at'] != null,
        createdAt = DateTime.parse(j['created_at']);

  final String id;

  /// player_joined, player_left, match_cancelled, ratings_open or ratings_revealed
  final String type;
  final String? matchId;
  final String venueName;
  final DateTime matchStart;
  final String playerName;
  final bool late;
  final bool isRead;
  final DateTime createdAt;
}
