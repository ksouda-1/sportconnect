import 'package:flutter/widgets.dart';

import '../api/api_client.dart';

const supportedLocales = [Locale('en'), Locale('tr')];

/// Every text in the app: key → (English, Turkish). `{name}` marks a value filled in by [Translate.t].
const strings = <String, (String, String)>{
  // General
  'app_name': ('SportConnect Istanbul', 'SportConnect İstanbul'),
  'cancel_action': ('Not now', 'Vazgeç'),
  'close': ('Close', 'Kapat'),
  'save': ('Save', 'Kaydet'),
  'retry': ('Try again', 'Tekrar dene'),
  'optional': ('optional', 'isteğe bağlı'),
  'not_set': ('Not set', 'Belirtilmedi'),
  'page_not_found': ('This page does not exist.', 'Böyle bir sayfa yok.'),
  'offline_title': ("Can't reach SportConnect", "SportConnect'e ulaşılamıyor"),

  // Navigation
  'nav_matches': ('Matches', 'Maçlar'),
  'nav_venues': ('Pitches', 'Sahalar'),
  'nav_my': ('My matches', 'Maçlarım'),
  'nav_profile': ('Profile', 'Profil'),
  'notifications': ('Notifications', 'Bildirimler'),
  'notifications_unread': ('Notifications, {n} unread', 'Bildirimler, {n} okunmamış'),
  'switch_language': ("Türkçe'ye geç", 'Switch to English'),

  // Accounts
  'log_in': ('Log in', 'Giriş yap'),
  'log_out': ('Log out', 'Çıkış yap'),
  'register': ('Create account', 'Hesap oluştur'),
  'login_title': ('Log in to play', 'Oynamak için giriş yap'),
  'register_title': ('Create your account', 'Hesabını oluştur'),
  'no_account': ('New here? Create an account', 'Yeni misin? Hesap oluştur'),
  'have_account': ('Already have an account? Log in', 'Zaten hesabın var mı? Giriş yap'),
  'email': ('Email', 'E-posta'),
  'password': ('Password', 'Şifre'),
  'show_password': ('Show password', 'Şifreyi göster'),
  'hide_password': ('Hide password', 'Şifreyi gizle'),
  'password_hint': (
    'At least 8 characters, with a digit and a special character',
    'En az 8 karakter, bir rakam ve bir özel karakter'
  ),
  'full_name': ('Full name', 'Ad soyad'),
  'district': ('District', 'İlçe'),
  'accept_privacy': ('I have read and accept the privacy notice (KVKK)', 'Aydınlatma metnini (KVKK) okudum ve kabul ediyorum'),
  'read_privacy': ('Read the privacy notice', 'Aydınlatma metnini oku'),
  'privacy_title': ('Privacy notice (KVKK)', 'Aydınlatma metni (KVKK)'),
  'privacy_body': (
    'SportConnect Istanbul is a graduation project at Altınbaş University.\n\n'
        'What we store: your name, email address, an encrypted form of your password, and, if you add them, your '
        'district, position, skill level and university email. We also store the matches you host, join or leave, '
        'your notifications, the ratings you give and get after a match, and whether you missed a match.\n\n'
        'Why: to run your account and to organize matches. We do not sell your data or use it for advertising.\n\n'
        'What others see: logged-in players can see your profile: name, district, position, skill level, '
        'university, reliability score and number of missed matches. The score comes from ratings, missed matches '
        'and leaving or cancelling late. Players you rate see the result without your name, but in a small match '
        'they may guess. The players of a match see who missed it. Your name, position and skill level also appear in the player lists of your matches, which '
        'anyone can open. Nobody else sees your email addresses.\n\n'
        'Your rights: under KVKK (Law No. 6698) you can see and correct your data, download a copy, and delete your '
        'account at any time from your profile. Deleting removes your personal details and the ratings you got right '
        'away; past matches and the ratings you gave stay, without your name.',
    'SportConnect İstanbul, Altınbaş Üniversitesi bünyesinde bir bitirme projesidir.\n\n'
        'Neleri saklıyoruz: adın, e-posta adresin, şifrenin şifrelenmiş hali ve eklersen ilçen, mevkin, seviyen ve '
        'üniversite e-postan. Ayrıca düzenlediğin, katıldığın veya ayrıldığın maçları, bildirimlerini, maçtan sonra '
        'verdiğin ve aldığın puanları ve bir maça gelmediğin bilgisini saklıyoruz.\n\n'
        'Neden: hesabını yönetmek ve maçları düzenlemek için. Verilerini satmıyoruz ve reklam için kullanmıyoruz.\n\n'
        'Başkaları ne görür: giriş yapmış oyuncular profilini görebilir: ad, ilçe, mevki, seviye, üniversite, '
        'güvenilirlik puanı ve gelmediğin maç sayısı. Bu puan, verilen puanlara, gelmediğin maçlara ve geç ayrılma '
        'veya iptallere göre hesaplanır. Puan verdiğin oyuncular sonucu adın olmadan görür, ama az kişili bir maçta '
        'tahmin edebilirler. Maça kimin gelmediğini o maçın oyuncuları görür. '
        'Adın, mevkin ve seviyen, herkesin açabildiği maç sayfalarındaki oyuncu listelerinde de görünür. E-posta '
        'adreslerini başka kimse görmez.\n\n'
        'Hakların: 6698 sayılı KVKK kapsamında verilerini görebilir, düzeltebilir, bir kopyasını indirebilir ve '
        'hesabını istediğin zaman profilinden silebilirsin. Hesabını sildiğinde kişisel bilgilerin ve aldığın puanlar '
        'hemen kaldırılır; geçmiş maçlar ve verdiğin puanlar adın olmadan kalır.'
  ),

  // Form problems
  'invalid_email': ('Enter a valid email address', 'Geçerli bir e-posta adresi gir'),
  'invalid_password': ('This password is not allowed', 'Bu şifre kabul edilmiyor'),
  'invalid_password_length': ('Use at least 8 characters', 'En az 8 karakter kullan'),
  'invalid_password_digit': ('Add at least one digit', 'En az bir rakam ekle'),
  'invalid_password_special': ('Add at least one special character, like ! or ?', '! veya ? gibi en az bir özel karakter ekle'),
  'invalid_full_name': ('Enter your name (at most 100 characters)', 'Adını gir (en fazla 100 karakter)'),
  'invalid_edu_email': ('Use your university address, ending in .edu.tr', '.edu.tr ile biten üniversite adresini kullan'),
  'invalid_privacy': ('You need to accept the privacy notice', 'Aydınlatma metnini kabul etmelisin'),
  'password_required': ('Enter your password', 'Şifreni gir'),

  // Matches
  'headline_spots': ('{n} spots left {when} at {time}', '{when} {time} maçında {n} kişilik yer var'),
  'headline_one': ('One spot left {when} at {time}', '{when} {time} maçında tek yer kaldı'),
  'headline_today': ('today', 'Bugün'),
  'headline_tonight': ('tonight', 'Bu akşam'),
  'headline_tomorrow': ('tomorrow', 'Yarın'),
  'headline_on': ('on {day}', '{day}'),
  'headline_none': ('Football in Istanbul, any night', "İstanbul'da her akşam futbol"),
  'number_words': ('One Two Three Four Five Six Seven Eight Nine Ten', 'bir iki üç dört beş altı yedi sekiz dokuz on'),
  'hero_match': ('{format} at {venue}, about {price} each when full.', '{venue}, {format}. Dolunca kişi başı yaklaşık {price}.'),
  'hero_sub': ('Find a football match in Istanbul, or host your own.', "İstanbul'da bir maç bul ya da kendi maçını düzenle."),
  'take_spot': ('Take a spot', 'Yerini al'),
  'today': ('Today', 'Bugün'),
  'tomorrow': ('Tomorrow', 'Yarın'),
  'days_all': ('All', 'Tüm'),
  'days_all_2': ('days', 'günler'),
  'host_match': ('Host a match', 'Maç düzenle'),
  'filter_format': ('Format', 'Format'),
  'filter_district': ('District', 'İlçe'),
  'filter_any_format': ('Any format', 'Tüm formatlar'),
  'filter_any_district': ('All districts', 'Tüm ilçeler'),
  'filter_has_space': ('With space', 'Yer olanlar'),
  'filter_campus': ('Campus only', 'Sadece kampüs'),
  'clear_filters': ('Clear filters', 'Filtreleri temizle'),
  'no_matches': ('No upcoming matches yet. Pick a pitch and host the first one.', 'Henüz yaklaşan maç yok. Bir saha seç ve ilk maçı sen düzenle.'),
  'no_matches_filtered': ('No matches fit these filters.', 'Bu filtrelere uyan maç yok.'),
  'spots_left': ('spots left', 'boş yer'),
  'spot_left': ('spot left', 'boş yer'),
  'n_players': ('{n} players', '{n} oyuncu'),
  'fixture_line': ('{format} in {district}', '{district}, {format}'),
  'status_full': ('Full', 'Dolu'),
  'status_cancelled': ('Cancelled', 'İptal edildi'),
  'status_completed': ('Played', 'Oynandı'),
  'status_started': ('In progress', 'Devam ediyor'),
  'campus_only_short': ('{name} students only', 'Yalnızca {name} öğrencileri'),
  'campus_only_of': ('Only for verified students of {name}', 'Yalnızca doğrulanmış {name} öğrencileri için'),
  'players_count': ('{n} of {max} players', '{n}/{max} oyuncu'),
  'of_max': (' of {max}', '/{max}'),
  'enough_hint': ("Enough players for a {format}, so it's on.", '{format} için yeterli oyuncu var, maç oynanıyor.'),
  'youre_in': ("You're in.", 'Kadrodasın.'),
  'min_hint': ('A {format} needs at least {n} players', '{format} için en az {n} oyuncu gerekir'),
  'host': ('Host', 'Düzenleyen'),
  'hosted_by': ('Hosted by {name}', 'Düzenleyen: {name}'),
  'deleted_player': ('Deleted player', 'Silinmiş oyuncu'),
  'you': ('You', 'Sen'),
  'price_title': ('Price', 'Ücret'),
  'price_pitch': ('{price} for the pitch', 'Saha ücreti {price}'),
  'price_pitch_estimate': ('About {price} for the pitch (estimate)', 'Saha ücreti yaklaşık {price} (tahmini)'),
  'price_each_now': ('About {price} each with {n} players', '{n} oyuncuyla kişi başı yaklaşık {price}'),
  'price_each_alone': ('Split between the players', 'Oyuncular arasında bölüşülür'),
  'price_each_full': ('About {price} each when full', 'Dolunca kişi başı yaklaşık {price}'),
  'price_note': ('Players pay at the pitch. Nothing is charged here.', 'Ödeme sahada yapılır. Buradan ücret alınmaz.'),
  'address': ('Address', 'Adres'),
  'phone_label': ('Phone', 'Telefon'),
  'note': ('Note from the host', 'Düzenleyenin notu'),
  'see_pitch': ('See this pitch', 'Sahayı gör'),
  'when_until': ('{day}, until {time}', '{day}, bitiş {time}'),
  'bench': ('On the bench,\nrolling subs', 'Yedekler,\nserbest değişiklik'),
  'spot_free': ('Free', 'Boş'),
  'line_up_hint': (
    'Tap a shirt to see the player. Teams and places are picked at the pitch.',
    'Oyuncuyu görmek için formaya dokun. Takımlar ve yerler sahada belirlenir.'
  ),
  'line_up_hint_join': (
    'Tap a shirt to see the player, or an empty one to join. Teams and places are picked at the pitch.',
    'Oyuncuyu görmek için formaya, katılmak için boş formaya dokun. Takımlar ve yerler sahada belirlenir.'
  ),
  'see_profile': ('See profile', 'Profili gör'),
  'skill': ('Skill level', 'Seviye'),
  'skill_beginner': ('Beginner', 'Başlangıç'),
  'skill_intermediate': ('Intermediate', 'Orta'),
  'skill_advanced': ('Advanced', 'İleri'),
  'skill_any': ('All levels', 'Tüm seviyeler'),
  'position': ('Position', 'Mevki'),
  'position_goalkeeper': ('Goalkeeper', 'Kaleci'),
  'position_defender': ('Defender', 'Defans'),
  'position_midfielder': ('Midfielder', 'Orta saha'),
  'position_forward': ('Forward', 'Forvet'),

  // Joining, leaving, cancelling
  'join': ('Join match', 'Maça katıl'),
  'joined_done': ("You're in. See you on the pitch!", 'Katıldın. Sahada görüşürüz!'),
  'leave': ('Leave match', 'Maçtan ayrıl'),
  'leave_question': ('Leave this match?', 'Bu maçtan ayrılmak istiyor musun?'),
  'leave_text': ('Your spot opens up for someone else, and the host is told.', 'Yerin başkasına açılır ve düzenleyene haber verilir.'),
  'leave_late_text': (
    'Kickoff is less than 4 hours away, so this counts as leaving late and lowers your reliability score. The host is told.',
    'Maça 4 saatten az kaldı; bu yüzden geç ayrılma sayılır ve güvenilirlik puanını düşürür. Düzenleyene haber verilir.'
  ),
  'left_done': ('You left the match', 'Maçtan ayrıldın'),
  'cancel_match': ('Cancel match', 'Maçı iptal et'),
  'cancel_question': ('Cancel this match?', 'Bu maçı iptal etmek istiyor musun?'),
  'cancel_text': ('All players are told and the time slot becomes free. You cannot undo this.', 'Tüm oyunculara haber verilir ve saat boşa çıkar. Bu işlem geri alınamaz.'),
  'cancel_late_text': (
    'Kickoff is less than 6 hours away, so this counts as cancelling late and lowers your reliability score. All players are told. You cannot undo this.',
    'Maça 6 saatten az kaldı; bu yüzden geç iptal sayılır ve güvenilirlik puanını düşürür. Tüm oyunculara haber verilir. Bu işlem geri alınamaz.'
  ),
  'cancelled_done': ('Match cancelled', 'Maç iptal edildi'),
  'login_to_join': ('Log in to join', 'Katılmak için giriş yap'),
  'verify_to_join': ('Verify your student email', 'Öğrenci e-postanı doğrula'),
  'why_verify': ('This match is only for verified students of {name}.', 'Bu maç yalnızca doğrulanmış {name} öğrencilerine açık.'),
  'why_other_campus': ('This match is only for students of {name}.', 'Bu maç yalnızca {name} öğrencilerine açık.'),
  'why_full': ('This match is full. Check back in case someone leaves.', 'Bu maç dolu. Ayrılan olursa diye tekrar bak.'),
  'why_started': ('This match has already started.', 'Bu maç başladı.'),
  'why_completed': ('This match has been played.', 'Bu maç oynandı.'),
  'why_rate': ('This match has been played. How were the others?', 'Bu maç oynandı. Diğerleri nasıldı?'),
  'why_cancelled': ('This match was cancelled.', 'Bu maç iptal edildi.'),

  // Ratings
  'rate_title': ('Rate the players', 'Oyuncuları puanla'),
  'ratings_title': ('Ratings', 'Puanlar'),
  'see_ratings': ('See ratings', 'Puanları gör'),
  'back_to_match': ('Back to the match', 'Maça dön'),
  'rate_intro': (
    'You can rate and change your mind until {day}, {time}. Nobody sees anything before that, unless everyone has rated everyone. Players then see their result without names. Someone only counts as absent when at least half of the others say so.',
    '{day}, {time} saatine kadar puan verebilir ve fikrini değiştirebilirsin. Herkes herkesi puanlamadıkça o zamana kadar kimse bir şey görmez. Sonra oyuncular sonuçlarını isimsiz olarak görür. Bir oyuncu, ancak diğerlerinin en az yarısı söylerse gelmemiş sayılır.'
  ),
  'rate_closed': ('Rating closed on {day}, {time}. There is nothing to show.', 'Puanlama {day}, {time} itibarıyla kapandı. Gösterilecek bir şey yok.'),
  'rate_revealed': ('The ratings are in and can no longer be changed.', 'Puanlar açıklandı ve artık değiştirilemez.'),
  'rate_nobody': ('There was nobody else in this match to rate.', 'Bu maçta puanlanacak başka kimse yoktu.'),
  'rate_save': ('Save ratings', 'Puanları kaydet'),
  'rate_saved': ('Ratings saved', 'Puanlar kaydedildi'),
  'rate_progress': ('{n} of {max} rated', '{max} oyuncudan {n} puanlandı'),
  'n_stars': ('{n} of 5 stars', '5 üzerinden {n} yıldız'),
  'tag_on_time': ('On time', 'Zamanında geldi'),
  'tag_good_sportsmanship': ('Good sport', 'Centilmen'),
  'tag_rough_play': ('Rough play', 'Sert oynadı'),
  'tag_no_show': ("Didn't come", 'Gelmedi'),
  'ratings_received': ('How the others rated you', 'Diğerleri seni nasıl puanladı'),
  'ratings_none': ('Nobody rated you in this match.', 'Bu maçta seni kimse puanlamadı.'),
  'you_no_show': (
    "At least half of the other players said you didn't come. This lowers your reliability score.",
    'Diğer oyuncuların en az yarısı gelmediğini söyledi. Bu, güvenilirlik puanını düşürür.'
  ),
  'from_one_player': ('out of 5, from 1 player', '5 üzerinden, 1 oyuncudan'),
  'from_n_players': ('out of 5, from {n} players', '5 üzerinden, {n} oyuncudan'),
  'no_shows_title': ("Didn't come", 'Gelmeyenler'),
  'ratings_given': ('Your ratings', 'Verdiğin puanlar'),
  'reliability': ('Reliability score', 'Güvenilirlik puanı'),
  'reliability_new': ('New member: everyone starts at 4.0', 'Yeni üye: herkes 4,0 ile başlar'),
  'reliability_based_on': ('Out of 5, from {n} rated matches', '5 üzerinden, puanlanan {n} maça göre'),
  'one_no_show': ('Missed 1 match', '1 maça gelmedi'),
  'n_no_shows': ('Missed {n} matches', '{n} maça gelmedi'),

  // Venues
  'venues_title': ('Pick a pitch', 'Saha seç'),
  'host_title': ('Pick a pitch, host a match', 'Saha seç, maç düzenle'),
  'host_sub': (
    "Choose a free hour and you're the first name on the team sheet. Others join from there.",
    'Boş bir saat seç, kadronun ilk ismi sen ol. Diğerleri sana katılır.'
  ),
  'previous': ('Previous', 'Önceki'),
  'next': ('Next', 'Sonraki'),
  'venues_sub': ('Choose a free hour to host a match.', 'Maç düzenlemek için boş bir saat seç.'),
  'no_venues': ('No pitches fit these filters.', 'Bu filtrelere uyan saha yok.'),
  'per_hour': ('{price} per hour', 'Saatlik {price}'),
  'per_hour_estimate': ('About {price} per hour (estimate)', 'Saatlik yaklaşık {price} (tahmini)'),
  'photo_credit': ('Photo: {name}', 'Fotoğraf: {name}'),
  'venue_demo': (
    'Demo: hours picked here are not reserved at the real pitch. Call the pitch to book.',
    'Demo: burada seçilen saat gerçek sahada ayrılmaz. Rezervasyon için sahayı ara.',
  ),
  'open_hours': ('Opening hours', 'Çalışma saatleri'),
  'pitch_outdoor_artificial_turf': ('Outdoor, artificial turf', 'Açık saha, suni çim'),
  'pitch_indoor_synthetic': ('Indoor, synthetic', 'Kapalı saha, sentetik'),
  'pick_slot': ('Pick a free hour', 'Boş bir saat seç'),
  'slot_open': ('Free', 'Boş'),
  'slot_booked': ('{n}/{max} players', '{n}/{max} oyuncu'),
  'slot_maintenance': ('Closed', 'Kapalı'),
  'slot_past': ('Past', 'Geçti'),
  'no_slots': ('No hours left on this day. Try another day.', 'Bu gün için saat kalmadı. Başka bir gün dene.'),

  // Creating
  'create_title': ('Host a match', 'Maç düzenle'),
  'create_submit': ('Create match', 'Maçı oluştur'),
  'create_capacity': ('{min}–{max} players, including you', 'Sen dahil {min}–{max} oyuncu'),
  'create_description': ('Note for players', 'Oyunculara not'),
  'create_campus': ('Only students of my university', 'Yalnızca benim üniversitem'),
  'create_campus_locked': ('Verify your student email first (in your profile)', 'Önce profilinden öğrenci e-postanı doğrula'),
  'created_done': ('Match created. You are the first player.', 'Maç oluşturuldu. İlk oyuncu sensin.'),

  // My matches
  'my_upcoming': ('Upcoming', 'Yaklaşan'),
  'my_past': ('Past', 'Geçmiş'),
  'my_upcoming_empty': ("You have no upcoming matches.", 'Yaklaşan maçın yok.'),
  'my_past_empty': ('Matches you have played will show up here.', 'Oynadığın maçlar burada görünecek.'),
  'find_match': ('Find a match', 'Maç bul'),
  'you_host': ('You host', 'Sen düzenliyorsun'),

  // Profile
  'edit_profile': ('Edit profile', 'Profili düzenle'),
  'profile_saved': ('Profile saved', 'Profil kaydedildi'),
  'member_since': ('Member since {date}', 'Üyelik: {date}'),
  'campus_title': ('Student verification', 'Öğrenci doğrulaması'),
  'campus_verified': ('Verified student of {name}', 'Doğrulanmış {name} öğrencisi'),
  'campus_explain': (
    'Verify your university email to join and host campus-only matches.',
    'Kampüs maçlarına katılmak ve düzenlemek için üniversite e-postanı doğrula.'
  ),
  'edu_email': ('University email', 'Üniversite e-postası'),
  'send_link': ('Send link', 'Bağlantı gönder'),
  'link_sent': (
    'We sent a link to {email}. Open it within 15 minutes, then come back here.',
    '{email} adresine bir bağlantı gönderdik. 15 dakika içinde aç, sonra buraya dön.'
  ),
  'check_verified': ("I've opened the link", 'Bağlantıyı açtım'),
  'not_verified_yet': ('Not verified yet. Open the link in the email first.', 'Henüz doğrulanmadı. Önce e-postadaki bağlantıyı aç.'),
  'other_address': ('Use another address', 'Başka adres kullan'),
  'my_data': ('My data', 'Verilerim'),
  'export_data': ('Download my data', 'Verilerimi indir'),
  'export_done': ('Your data was downloaded', 'Verilerin indirildi'),
  'delete_account': ('Delete account', 'Hesabı sil'),
  'delete_question': ('Delete your account?', 'Hesabını silmek istiyor musun?'),
  'delete_text': (
    'Your personal details are removed right away. Upcoming matches you host are cancelled, and you leave the others. You cannot undo this.',
    'Kişisel bilgilerin hemen kaldırılır. Düzenlediğin yaklaşan maçlar iptal edilir, diğerlerinden ayrılırsın. Bu işlem geri alınamaz.'
  ),
  'deleted_done': ('Your account was deleted', 'Hesabın silindi'),
  'player_title': ('Player', 'Oyuncu'),

  // Notifications
  'mark_all_read': ('Mark all as read', 'Tümünü okundu yap'),
  'no_notifications': ('Nothing yet. You will hear here when players join or leave, a match is cancelled, or the ratings open.', 'Henüz bir şey yok. Oyuncular katıldığında veya ayrıldığında, maç iptal edildiğinde ve puan verme zamanı geldiğinde burada göreceksin.'),
  'notif_player_joined': ('{player} joined your match', '{player} maçına katıldı'),
  'notif_player_left': ('{player} left your match', '{player} maçından ayrıldı'),
  'notif_player_left_late': ('{player} left your match at the last minute', '{player} maçından son anda ayrıldı'),
  'notif_match_cancelled': ('A match you joined was cancelled', 'Katıldığın bir maç iptal edildi'),
  'notif_ratings_open': ('How was the match? Rate the players', 'Maç nasıldı? Oyuncuları puanla'),
  'notif_ratings_revealed': ('The ratings of your match are in', 'Maçının puanları açıklandı'),
  'unread': ('Unread', 'Okunmadı'),

  // Errors: 'err_' + the API's error code
  'err_NETWORK': ("Can't reach the server. Check your connection and try again.", 'Sunucuya ulaşılamıyor. Bağlantını kontrol edip tekrar dene.'),
  'err_SERVER_ERROR': ('Something went wrong on our side. Try again.', 'Bizim tarafımızda bir sorun oluştu. Tekrar dene.'),
  'err_VALIDATION_ERROR': ('Check the highlighted fields.', 'İşaretli alanları kontrol et.'),
  'err_NOT_FOUND': ('This no longer exists.', 'Bu artık mevcut değil.'),
  'err_UNAUTHORIZED': ('Log in to continue.', 'Devam etmek için giriş yap.'),
  'err_INVALID_TOKEN': ('Your login has expired. Log in again.', 'Oturumun sona erdi. Tekrar giriş yap.'),
  'err_INVALID_CREDENTIALS': ('Email or password is incorrect.', 'E-posta veya şifre hatalı.'),
  'err_wrong_password': ('That password is incorrect.', 'Şifre hatalı.'),
  'err_ACCOUNT_LOCKED': ('Too many failed attempts. Try again in 15 minutes.', 'Çok fazla hatalı deneme. 15 dakika sonra tekrar dene.'),
  'err_ACCOUNT_SUSPENDED': ('This account is suspended.', 'Bu hesap askıya alındı.'),
  'err_EMAIL_TAKEN': ('This email is already registered. Log in instead.', 'Bu e-posta zaten kayıtlı. Giriş yapmayı dene.'),
  'err_MATCH_FULL': ('Someone just took the last spot.', 'Son yeri az önce başkası aldı.'),
  'err_MATCH_STARTED': ('This match has already started.', 'Bu maç başladı.'),
  'err_MATCH_CANCELLED': ('This match was cancelled.', 'Bu maç iptal edildi.'),
  'err_ALREADY_JOINED': ('You are already in this match.', 'Zaten bu maçtasın.'),
  'err_NOT_IN_MATCH': ('You are not in this match.', 'Bu maçta değilsin.'),
  'err_MATCH_NOT_OVER': ('You can rate the players when the match is over.', 'Maç bitince oyuncuları puanlayabilirsin.'),
  'err_RATING_CLOSED': ('The ratings of this match are closed.', 'Bu maçın puanlaması kapandı.'),
  'err_NOT_HOST': ('Only the host can cancel this match.', 'Bu maçı yalnızca düzenleyen iptal edebilir.'),
  'err_HOST_CANNOT_LEAVE': ('You host this match. Cancel it instead.', 'Bu maçı sen düzenliyorsun. Bunun yerine iptal et.'),
  'err_CAMPUS_ONLY': ('Only verified students of this university can join.', 'Yalnızca bu üniversitenin doğrulanmış öğrencileri katılabilir.'),
  'err_NOT_STUDENT_VERIFIED': ('Verify your student email first.', 'Önce öğrenci e-postanı doğrula.'),
  'err_SCHEDULE_CONFLICT': ('You already have a match at this time.', 'Bu saatte zaten bir maçın var.'),
  'err_SLOT_UNAVAILABLE': ('Someone just took this hour. Pick another one.', 'Bu saati az önce başkası aldı. Başka bir saat seç.'),
  'err_SLOT_IN_PAST': ('This hour has already started. Pick another one.', 'Bu saat başladı. Başka bir saat seç.'),
  'err_FORMAT_NOT_OFFERED': ('This pitch does not offer that format.', 'Bu sahada o format yok.'),
  'err_UNIVERSITY_NOT_RECOGNIZED': ("We don't know this university yet.", 'Bu üniversiteyi henüz tanımıyoruz.'),
  'err_EDU_EMAIL_TAKEN': ('This address is linked to another account.', 'Bu adres başka bir hesaba bağlı.'),
  'err_ALREADY_VERIFIED': ('Your account is already verified.', 'Hesabın zaten doğrulanmış.'),
  'err_TOO_MANY_REQUESTS': ('You can ask for 3 links per hour. Try again later.', 'Saatte en fazla 3 bağlantı isteyebilirsin. Daha sonra tekrar dene.'),
};

String translate(String languageCode, String key, [Map<String, Object> values = const {}]) {
  final entry = strings[key];
  assert(entry != null, 'Missing translation: $key');
  if (entry == null) return key;
  var text = languageCode == 'tr' ? entry.$2 : entry.$1;
  values.forEach((name, value) => text = text.replaceAll('{$name}', '$value'));
  return text;
}

extension Translate on BuildContext {
  /// The text for [key] in the current language.
  String t(String key, [Map<String, Object> values = const {}]) =>
      translate(Localizations.localeOf(this).languageCode, key, values);

  /// A message for anything that went wrong while talking to the API.
  String errorText(Object error) {
    final key = error is ApiException ? 'err_${error.code}' : 'err_SERVER_ERROR';
    return t(strings.containsKey(key) ? key : 'err_SERVER_ERROR');
  }

  /// The server stores deleted accounts under this fixed English name.
  String playerName(String name) => name == 'Deleted player' ? t('deleted_player') : name;

  String pitchType(String type) {
    final key = 'pitch_${type.toLowerCase().replaceAll(' ', '_')}';
    return strings.containsKey(key) ? t(key) : type;
  }
}
