import '../../services/analytics.dart';
import '../../services/app_settings.dart';
import '../../services/avatar_picker.dart';
import '../../services/avatar_repository.dart';
import '../../services/chat_service.dart';
import '../../services/detour_service.dart';
import '../../services/dispatch_repository.dart';
import '../../services/incident_repository.dart';
import '../../services/location_service.dart';
import '../../services/moderation_repository.dart';
import '../../services/my_reports_repository.dart';
import '../../services/photo_service.dart';
import '../../services/report_enricher.dart';
import '../../services/report_service.dart';
import '../../services/session_service.dart';
import '../../services/transparency_repository.dart';
import '../../services/user_admin_repository.dart';
import '../../services/vote_repository.dart';
import '../../services/place_search.dart';

/// Everything the home screen needs, wired once in main.dart. Tests pass fakes.
class HomeServices {
  const HomeServices({
    required this.session,
    required this.incidents,
    required this.location,
    required this.reports,
    required this.photos,
    required this.votes,
    required this.myReports,
    required this.settings,
    this.dispatch,
    this.userAdmin,
    this.moderation,
    this.analytics,
    this.chat,
    this.detour,
    this.enricher,
    this.avatars,
    this.avatarPicker,
    this.transparency,
    this.transparencySync,
    this.places,
  });

  /// Finds places named to Radar AI. Null turns place questions off.
  final PlaceSearch? places;

  final SessionService session;
  final IncidentRepository incidents;
  final LocationProvider location;
  final ReportService reports;
  final PhotoCapture photos;
  final VoteRepository votes;
  final MyReportsRepository myReports;
  final AppSettings settings;

  /// Staff queue actions. Null in tests that do not cover dispatch; the tab is hidden then.
  final DispatchRepository? dispatch;

  /// Admin user management. Null in tests that do not cover it; the tab is hidden then.
  final UserAdminRepository? userAdmin;

  /// Quarantine review and storage estimate for staff. Null hides the tab.
  final ModerationRepository? moderation;

  /// Admin analytics source. Null hides the tab.
  final AnalyticsRepository? analytics;

  /// Null in builds without a proxy. The Radar AI button is hidden then.
  final ChatService? chat;

  /// Null in builds without a proxy. The Safe route button is hidden then.
  final DetourService? detour;

  /// Null in builds without a proxy. Re-checks the user's offline-triaged reports.
  final ReportEnricher? enricher;

  /// Profile photos. Null in tests that do not cover them; initials show instead.
  final AvatarRepository? avatars;

  /// Camera or gallery for a new profile photo. Null hides "Change photo".
  final AvatarPicker? avatarPicker;

  /// The public report transparency log. Null hides the section in My Reports.
  final TransparencyRepository? transparency;

  /// Staff tool that adds log entries for older reports. Null hides the sync button.
  final TransparencySync? transparencySync;
}
