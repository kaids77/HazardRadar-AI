import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../models/incident.dart';
import '../../models/user_profile.dart';
import '../../services/photo_service.dart';
import '../../services/report_limit_policy.dart';
import '../../services/staff_auth.dart';
import '../../theme/app_theme.dart';
import '../account/account_sheet.dart';
import '../account/legal_consent_dialog.dart';
import '../account/name_dialog.dart';
import '../account/photo_actions.dart';
import '../common/app_logo.dart';
import '../common/feedback.dart';
import '../common/notification_badge.dart';
import '../common/pull_to_refresh.dart';
import '../common/user_avatar.dart';
import '../dispatch/analytics_screen.dart';
import '../dispatch/dispatch_screen.dart';
import '../dispatch/quarantine_screen.dart';
import '../dispatch/user_manager_screen.dart';
import '../map/incident_sheet.dart';
import '../map/map_screen.dart';
import '../report/wizard/report_wizard_screen.dart';
import '../reports/my_reports_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/staff_sign_in.dart';
import 'home_services.dart';

/// Waits for sign-in and the profile, then shows the tabs:
/// Radar (live map), My Reports, Dispatch (staff only), and Settings.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.services});

  final HomeServices services;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<UserProfile> _profile;
  int _tab = 0;

  /// The newest copy of the profile after an upgrade or a report. Replaces the
  /// loaded profile without rebuilding the map through a new future.
  UserProfile? _latest;

  /// The signed-in account's profile photo, and the uid it belongs to.
  Uint8List? _avatar;
  String? _avatarUid;

  /// Live subscription to the current user's profile document in Firestore.
  StreamSubscription<UserProfile>? _profileSub;
  String? _watchedUid;

  /// Live subscription to public incidents so the Radar tab can show an unread count
  /// badge when new reports arrive while the user is on another tab.
  StreamSubscription<List<Incident>>? _radarSub;
  List<Incident> _radarLatest = const [];
  Set<String>? _radarSeenIds;
  int _radarUnreadCount = 0;
  bool _radarUrgent = false;

  /// Live subscription to the user's own reports so the My Reports tab shows a
  /// notification badge whenever a report's status/crew/note changes (plus a reminder
  /// if a Level 3+ Sentinel has not chosen a focus badge yet).
  StreamSubscription<List<Incident>>? _myReportsSub;
  String? _myReportsUid;
  List<Incident> _myReportsLatest = const [];
  Map<String, String>? _myReportsSeenSignatures;
  Set<String> _updatedReportIds = const {};

  /// Live subscriptions for staff and admin notification badge counts on the Dispatch tab:
  /// open queue tickets, quarantined reports, and flagged users.
  StreamSubscription<List<Incident>>? _dispatchQueueSub;
  StreamSubscription<List<Incident>>? _quarantineSub;
  StreamSubscription<List<UserProfile>>? _adminUsersSub;
  int _dispatchQueueCount = 0;
  int _dispatchUrgentCount = 0;
  int _quarantineCount = 0;
  int _flaggedUsersCount = 0;

  /// True while the name dialog is open, so two triggers never stack two dialogs.
  bool _askingName = false;

  /// True while the mandatory legal consent dialog is open.
  bool _askingLegal = false;

  /// True after the user closes the moderator warning banner with the X button.
  bool _warnedDismissed = false;

  HomeServices get _s => widget.services;

  @override
  void initState() {
    super.initState();
    unawaited(_s.settings.load());
    _load();
  }

  @override
  void dispose() {
    _profileSub?.cancel();
    _radarSub?.cancel();
    _myReportsSub?.cancel();
    _stopStaffWatchers();
    super.dispose();
  }

  void _stopStaffWatchers() {
    _dispatchQueueSub?.cancel();
    _dispatchQueueSub = null;
    _quarantineSub?.cancel();
    _quarantineSub = null;
    _adminUsersSub?.cancel();
    _adminUsersSub = null;
  }

  void _watchStaffStreams(UserProfile profile) {
    if (!profile.isStaff) {
      _stopStaffWatchers();
      if (_dispatchQueueCount != 0 || _dispatchUrgentCount != 0 || _quarantineCount != 0 || _flaggedUsersCount != 0) {
        setState(() {
          _dispatchQueueCount = 0;
          _dispatchUrgentCount = 0;
          _quarantineCount = 0;
          _flaggedUsersCount = 0;
        });
      }
      return;
    }
    final dispatch = _s.dispatch;
    if (dispatch != null && _dispatchQueueSub == null) {
      _dispatchQueueSub = dispatch.watchQueue().listen(
        (items) {
          if (!mounted) return;
          final count = TabBadgeTracker.dispatchQueueCount(items);
          final urgent = TabBadgeTracker.dispatchUrgentHighCount(items);
          if (count != _dispatchQueueCount || urgent != _dispatchUrgentCount) {
            setState(() {
              _dispatchQueueCount = count;
              _dispatchUrgentCount = urgent;
            });
          }
        },
        onError: (_) {},
      );
    }
    final moderation = _s.moderation;
    if (moderation != null && _quarantineSub == null) {
      _quarantineSub = moderation.watchQuarantined().listen(
        (items) {
          if (!mounted) return;
          if (items.length != _quarantineCount) {
            setState(() => _quarantineCount = items.length);
          }
        },
        onError: (_) {},
      );
    }
    final userAdmin = _s.userAdmin;
    if (profile.isAdmin && userAdmin != null && _adminUsersSub == null) {
      _adminUsersSub = userAdmin.watchUsers().listen(
        (users) {
          if (!mounted) return;
          final flagged = TabBadgeTracker.flaggedUsersCount(users);
          if (flagged != _flaggedUsersCount) {
            setState(() => _flaggedUsersCount = flagged);
          }
        },
        onError: (_) {},
      );
    } else if (!profile.isAdmin && _adminUsersSub != null) {
      _adminUsersSub?.cancel();
      _adminUsersSub = null;
      _flaggedUsersCount = 0;
    }
  }

  void _watchRadar() {
    if (_radarSub != null) return;
    _radarSub = _s.incidents.watchActivePublic().listen(
      (incidents) {
        if (!mounted) return;
        _radarLatest = incidents;
        if (_radarSeenIds == null || _tab == 0) {
          _radarSeenIds = {for (final i in incidents) i.id};
          if (_radarUnreadCount != 0 || _radarUrgent) {
            setState(() {
              _radarUnreadCount = 0;
              _radarUrgent = false;
            });
          }
          return;
        }
        final unseen = [for (final i in incidents) if (!_radarSeenIds!.contains(i.id)) i];
        final count = unseen.length;
        final urgent = unseen.any((i) => i.riskLevel == 'High');
        if (count != _radarUnreadCount || urgent != _radarUrgent) {
          setState(() {
            _radarUnreadCount = count;
            _radarUrgent = urgent;
          });
        }
      },
      onError: (_) {},
    );
  }

  void _markRadarSeen() {
    if (_radarLatest.isNotEmpty) {
      _radarSeenIds = {for (final i in _radarLatest) i.id};
    }
    _radarUnreadCount = 0;
    _radarUrgent = false;
  }

  void _watchMyReports(UserProfile profile) {
    if (_myReportsUid == profile.uid && _myReportsSub != null) return;
    _myReportsSub?.cancel();
    _myReportsUid = profile.uid;
    _myReportsSeenSignatures = null;
    _updatedReportIds = const {};
    _myReportsLatest = const [];
    _myReportsSub = _s.myReports.watchMine(profile.uid).listen(
      (reports) {
        if (!mounted) return;
        _myReportsLatest = reports;
        if (_myReportsSeenSignatures == null) {
          _myReportsSeenSignatures = TabBadgeTracker.snapshotReportSignatures(reports);
          return;
        }
        final updated = <String>{};
        for (final report in reports) {
          final prev = _myReportsSeenSignatures![report.id];
          if (prev != null && prev != TabBadgeTracker.reportSignature(report)) {
            updated.add(report.id);
          }
        }
        // Record any newly filed reports in the baseline so filing a report doesn't alert the filer.
        for (final report in reports) {
          _myReportsSeenSignatures!.putIfAbsent(report.id, () => TabBadgeTracker.reportSignature(report));
        }
        if (_tab == 1) {
          // While viewing My Reports, keep the updated set visible for card badges,
          // and snapshot signatures when leaving or switching tabs.
          setState(() => _updatedReportIds = updated);
          return;
        }
        if (updated.length != _updatedReportIds.length || !updated.containsAll(_updatedReportIds)) {
          setState(() => _updatedReportIds = updated);
        }
      },
      onError: (_) {},
    );
  }

  void _markMyReportsSeen() {
    if (_myReportsLatest.isNotEmpty) {
      _myReportsSeenSignatures = TabBadgeTracker.snapshotReportSignatures(_myReportsLatest);
    }
    _updatedReportIds = const {};
  }

  int _myReportsBadgeFor(UserProfile profile) {
    final badgeReminder =
        (profile.tier >= UserProfile.tierSentinel && profile.focusBadge == null) ? 1 : 0;
    return _updatedReportIds.length + badgeReminder;
  }

  void _watchProfile(UserProfile profile) {
    if (_watchedUid == profile.uid && _profileSub != null) return;
    _profileSub?.cancel();
    _watchedUid = profile.uid;
    _warnedDismissed = false;
    _profileSub = _s.session.profiles.watchProfile(profile.uid).listen((live) {
      if (!mounted) return;
      final previousTier = _latest?.tier;
      final previousStatus = _latest?.accountStatus;
      setState(() {
        _latest = live;
        if (previousStatus != UserProfile.accountWarned && live.accountStatus == UserProfile.accountWarned) {
          _warnedDismissed = false;
        }
      });
      _watchStaffStreams(live);
      unawaited(_syncAvatar(live));
      if (previousTier != null && live.tier > previousTier) {
        _success('Level up: you are now a ${live.tierTitle}.');
      }
    });
  }

  void _load() {
    _profile = _start();
    _profile.then(_afterLoad, onError: (_) {});
  }

  /// Starts the session, then re-checks offline-triaged reports in the background.
  Future<UserProfile> _start() async {
    await _s.settings.load();
    final profile = await _s.session.start();
    final enricher = _s.enricher;
    if (enricher != null) unawaited(enricher.enrichPending(profile.uid));
    return profile;
  }

  /// Loads the photo and, for an account without a name, asks for one.
  void _afterLoad(UserProfile profile) {
    if (!mounted) return;
    _watchProfile(profile);
    _watchRadar();
    _watchMyReports(profile);
    _watchStaffStreams(profile);
    unawaited(_syncAvatar(profile));
    final legalOnlyLocal = _s.session.hasAccount && profile.legalAcceptedAt == null;
    if (_needsLegalConsent(profile) || legalOnlyLocal || _needsName(profile)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_runPostSignInGates(profile));
      });
    }
  }

  /// Ensures a signed-in user accepts legal agreements first, then confirms their display name if missing.
  Future<void> _runPostSignInGates(UserProfile profile, {bool requireNameIfPresent = false}) async {
    await _ensureLegalConsent(profile);
    if (!mounted) return;
    if (requireNameIfPresent || _needsName(profile)) {
      await _promptName(profile, required: true);
    }
  }

  /// Accounts accept the agreements once. The acceptance is saved on the account in
  /// Firestore (any device) and on this device (works offline and for accounts that
  /// accepted before it was saved online).
  bool _needsLegalConsent(UserProfile profile) =>
      _s.session.hasAccount && profile.legalAcceptedAt == null && !_s.settings.hasAcceptedLegal(profile.uid);

  Future<void> _ensureLegalConsent(UserProfile profile) async {
    if (!_s.session.hasAccount || !mounted) return;
    if (profile.legalAcceptedAt == null && _s.settings.hasAcceptedLegal(profile.uid)) {
      // Accepted on this device before it was saved online: save it to the account now.
      unawaited(_saveLegalOnline(profile.uid));
      return;
    }
    if (_askingLegal || !_needsLegalConsent(profile)) return;
    _askingLegal = true;
    try {
      final accepted = await askLegalConsent(context);
      if (accepted && mounted) {
        await _s.settings.acceptLegal(profile.uid);
        await _saveLegalOnline(profile.uid);
      }
    } finally {
      _askingLegal = false;
    }
  }

  /// Saves the acceptance on the account. A failure (offline) is retried at the next
  /// sign-in, because this device still remembers the acceptance.
  Future<void> _saveLegalOnline(String uid) async {
    try {
      await _s.session.profiles.acceptLegal(uid);
    } catch (_) {}
  }

  void _retry() {
    setState(() {
      _latest = null;
      _load();
    });
  }

  void _success(String message) {
    if (mounted) showSuccess(context, message);
  }

  void _error(String message) {
    if (mounted) showError(context, message);
  }

  /// Google and staff email accounts have a name. Guests stay anonymous.
  bool _needsName(UserProfile profile) =>
      _s.session.hasAccount && (profile.displayName == null || profile.displayName!.trim().isEmpty);

  /// The name shown in the top bar and Settings.
  String _nameOf(UserProfile profile) {
    final name = profile.displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    return _s.session.hasAccount ? profile.tierTitle : 'Guest';
  }

  /// Loads the photo once per account. Guests have none.
  Future<void> _syncAvatar(UserProfile profile) async {
    final repo = _s.avatars;
    if (repo == null || !_s.session.hasAccount) {
      if (_avatar != null || _avatarUid != null) {
        setState(() {
          _avatar = null;
          _avatarUid = null;
        });
      }
      return;
    }
    if (_avatarUid == profile.uid) return;
    _avatarUid = profile.uid;
    _avatar = null;
    try {
      final bytes = await repo.load(profile.uid);
      if (mounted && _avatarUid == profile.uid) setState(() => _avatar = bytes);
    } catch (_) {
      // No photo is fine; initials show instead.
    }
  }

  /// Reloads the profile so counts and points are current. Keeps the old copy on failure.
  /// Announces a level gained since the last copy.
  Future<UserProfile?> _refresh() async {
    final previousTier = _latest?.tier;
    try {
      final profile = await _s.session.start();
      if (!mounted) return profile;
      setState(() => _latest = profile);
      _watchProfile(profile);
      _watchMyReports(profile);
      _watchStaffStreams(profile);
      unawaited(_syncAvatar(profile));
      if (previousTier != null && profile.tier > previousTier) {
        _success('Level up: you are now a ${profile.tierTitle}.');
      }
      return profile;
    } catch (_) {
      return null;
    }
  }

  Future<void> _promptName(UserProfile profile, {required bool required}) async {
    if (_askingName) return;
    _askingName = true;
    try {
      final name = await askDisplayName(
        context,
        initial: profile.displayName ?? _s.session.googleName,
        required: required,
      );
      if (name == null || !mounted || name == profile.displayName) return;
      final updated = await _s.session.saveDisplayName(profile.uid, name);
      if (!mounted) return;
      setState(() => _latest = updated);
      _success('Name saved.');
    } catch (_) {
      _error('Could not save your name. Try again.');
    } finally {
      _askingName = false;
    }
  }

  Future<void> _changePhoto(UserProfile profile) async {
    final picker = _s.avatarPicker;
    final repo = _s.avatars;
    if (picker == null || repo == null) return;
    final action = await askPhotoAction(context, hasPhoto: _avatar != null);
    if (action == null || !mounted) return;
    try {
      switch (action) {
        case RemovePhoto():
          await repo.remove(profile.uid);
          if (mounted) setState(() => _avatar = null);
          _success('Photo removed.');
        case PickPhoto(:final source):
          final bytes = await picker.pick(source);
          if (bytes == null) return;
          await repo.save(profile.uid, bytes);
          if (mounted) {
            setState(() {
              _avatar = bytes;
              _avatarUid = profile.uid;
            });
          }
          _success('Photo saved.');
      }
    } on PhotoTooLargeException {
      _error('That photo is too large. Try another one.');
    } catch (error) {
      const message = 'Could not save the photo. Try again.';
      _error(kDebugMode ? '$message\n$error' : message);
    }
  }

  Future<void> _setCreditName(UserProfile profile, bool on) async {
    try {
      await _s.session.profiles.setCreditName(profile.uid, on);
      await _refresh();
      _success(on
          ? 'Your name now shows on your resolved reports.'
          : 'Your name is hidden on your resolved reports.');
    } catch (_) {
      _error('Could not save this setting. Try again.');
    }
  }

  Future<void> _pickBadge(UserProfile profile, String badge) async {
    try {
      await _s.session.profiles.setFocusBadge(profile.uid, badge);
      await _refresh();
      _success('Badge saved.');
    } catch (_) {
      _error('Could not save your badge. Try again.');
    }
  }

  /// Opens the account sheet. After a Google sign-in the user confirms their name.
  Future<UserProfile?> _openAccount(UserProfile profile, {UpgradeReason reason = UpgradeReason.manual}) async {
    final upgraded = await showAccountSheet(context, profile: profile, session: _s.session, reason: reason);
    if (upgraded == null || !mounted) return null;
    setState(() => _latest = upgraded);
    _watchProfile(upgraded);
    _watchMyReports(upgraded);
    _success('Signed in with Google. You are now a ${upgraded.tierTitle}.');
    unawaited(_syncAvatar(upgraded));
    await _runPostSignInGates(upgraded, requireNameIfPresent: true);
    return _latest ?? upgraded;
  }

  /// Checks the daily limit with a fresh profile before opening the camera.
  Future<void> _openReport() async {
    final profile = await _refresh();
    if (!mounted) return;
    if (profile == null) {
      _error('Could not check your account. Try again.');
      return;
    }

    final allowance = ReportLimitPolicy.check(profile, DateTime.now());
    if (allowance.block == ReportBlock.guestLimit) {
      await _openAccount(profile, reason: UpgradeReason.reportLimit);
      return;
    }
    final blocked = ReportLimitPolicy.explain(allowance);
    if (blocked != null) {
      _error(blocked);
      return;
    }

    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ReportWizardScreen(reports: _s.reports, photos: _s.photos, location: _s.location),
      ),
    );
    if (sent == true && mounted) {
      _success('Report sent. Thank you.');
      unawaited(_refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UserProfile>(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _Frame(body: Center(child: CircularProgressIndicator(color: AppColors.redOrange)));
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return _Frame(
            body: PullToRefresh(
              onRefresh: () async {
                _retry();
                await _profile.then((_) {}, onError: (_) {});
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(24, 96, 24, 24),
                children: [
                  _ErrorState(
                    onRetry: _retry,
                    // Shows the real cause in debug builds only. Release builds show the generic message.
                    detail: kDebugMode ? '${snapshot.error}' : null,
                  ),
                ],
              ),
            ),
          );
        }
        return _tabs(_latest ?? snapshot.data!);
      },
    );
  }

  Widget _tabs(UserProfile profile) {
    final radar = Column(
      children: [
        if (profile.accountStatus == UserProfile.accountWarned && !_warnedDismissed)
          _WarnedBanner(onDismiss: () => setState(() => _warnedDismissed = true)),
        Expanded(
          child: MapScreen(
            incidents: _s.incidents,
            location: _s.location,
            profile: profile,
            votes: _s.votes,
            chat: _s.chat,
            detour: _s.detour,
            settings: _s.settings,
            transparency: _s.transparency,
            onReport: _openReport,
            onUpgrade: () => _openAccount(profile, reason: UpgradeReason.vote),
          ),
        ),
      ],
    );
    final staffAuth = _s.session.staffAuth;
    final dispatch = _s.dispatch;
    final showDispatch = profile.isStaff && dispatch != null;
    final hasAccount = _s.session.hasAccount;
    final name = _nameOf(profile);
    final pages = <Widget>[
      radar,
      MyReportsScreen(
        profile: profile,
        reports: _s.myReports,
        updatedIds: _updatedReportIds,
        onSignIn: () => _openAccount(profile),
        onPickBadge: (badge) => _pickBadge(profile, badge),
        onRefresh: _refresh,
        onOpenIncident: (incident) {
          if (_updatedReportIds.contains(incident.id)) {
            setState(() {
              _updatedReportIds = {..._updatedReportIds}..remove(incident.id);
              _myReportsSeenSignatures?[incident.id] = TabBadgeTracker.reportSignature(incident);
            });
          }
          showIncidentSheet(
            context,
            incident: incident,
            profile: profile,
            incidents: _s.incidents,
            votes: _s.votes,
            location: _s.location,
            autoLoadPhoto: !_s.settings.dataSaver,
            onUpgrade: () => _openAccount(profile, reason: UpgradeReason.vote),
          );
        },
        transparency: _s.transparency,
      ),
      if (showDispatch)
        DispatchScreen(
          key: ValueKey(profile.uid),
          profile: profile,
          dispatch: dispatch,
          users: _s.userAdmin,
          avatars: _s.avatars,
          queueCount: _dispatchQueueCount,
          queueUrgent: _dispatchUrgentCount > 0,
          tabCounts: {
            'Quarantine': _quarantineCount,
            'Users': _flaggedUsersCount,
            'Analytics': _dispatchUrgentCount,
          },
          urgentTabs: {
            if (_quarantineCount > 0) 'Quarantine',
            if (_dispatchUrgentCount > 0) 'Analytics',
            // Warned, suspended, or banned users need an admin's attention, like the others.
            if (_flaggedUsersCount > 0) 'Users',
          },
          staffTabs: [
            if (_s.moderation case final moderation?)
              (
                'Quarantine',
                QuarantineScreen(
                  profile: profile,
                  moderation: moderation,
                  incidents: _s.incidents,
                  onSyncTransparency: profile.isAdmin ? _s.transparencySync?.syncMissing : null,
                  users: _s.userAdmin,
                  avatars: _s.avatars,
                ),
              ),
          ],
          adminTabs: [
            if (_s.userAdmin case final users?)
              ('Users', UserManagerScreen(admin: profile, users: users, avatars: _s.avatars)),
            if (_s.analytics case final analytics?)
              ('Analytics', AnalyticsScreen(analytics: analytics, moderation: _s.moderation)),
          ],
        ),
      SettingsScreen(
        profile: profile,
        settings: _s.settings,
        name: name,
        photo: _avatar,
        hasAccount: hasAccount,
        onAccount: () => _openAccount(profile),
        onEditName: hasAccount ? () => _promptName(profile, required: false) : null,
        onChangePhoto: hasAccount && _s.avatarPicker != null && _s.avatars != null ? () => _changePhoto(profile) : null,
        onCreditName: hasAccount && profile.tier >= UserProfile.tierCivicScout ? (on) => _setCreditName(profile, on) : null,
        onRefresh: _refresh,
        staffSection: staffAuth == null
            ? null
            : StaffSignInSection(
                profile: profile,
                isEmailSession: staffAuth.isEmailSession,
                googleEmail: staffAuth.googleEmail,
                hasPassword: staffAuth.hasPassword,
                onCheckAccess: _refresh,
                onSignIn: _signInStaff,
                onSetPassword: (password) async {
                  await staffAuth.setPassword(password);
                  if (mounted) setState(() {});
                },
              ),
        onSignOut: staffAuth == null ? null : _signOutStaff,
      ),
    ];
    final tab = _tab.clamp(0, pages.length - 1);
    final myReportsBadge = _myReportsBadgeFor(profile);
    final dispatchBadge = _dispatchQueueCount + _quarantineCount + (profile.isAdmin ? _flaggedUsersCount : 0);
    final dispatchUrgent = _dispatchUrgentCount > 0 || _quarantineCount > 0;
    final settingsBadge = TabBadgeTracker.settingsReminderCount(profile, hasAccount: hasAccount);
    final settingsUrgent = profile.accountStatus != UserProfile.accountActive;
    return _Frame(
      account: _AccountButton(
        name: name,
        photo: _avatar,
        // Guests show a person icon instead of initials.
        initialsFrom: hasAccount ? name : null,
        badgeCount: settingsBadge,
        badgeUrgent: settingsUrgent,
        onPressed: () => _openAccount(profile),
      ),
      onReport: tab == 0 ? _openReport : null,
      body: IndexedStack(index: tab, children: pages),
      bottom: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (index) {
          final previousTab = _tab;
          setState(() {
            _tab = index;
            if (index == 0) _markRadarSeen();
            if (previousTab == 1 && index != 1) _markMyReportsSeen();
          });
          // Reload the profile on every tab switch, so a role an admin changed in the
          // console (for example ADMIN) shows up without restarting the app.
          unawaited(_refresh());
        },
        destinations: [
          NavigationDestination(
            icon: BadgedNavIcon(
              key: const ValueKey('nav-badge-radar'),
              icon: const Icon(Icons.radar),
              count: tab == 0 ? 0 : _radarUnreadCount,
              urgent: _radarUrgent,
              semanticLabel: '$_radarUnreadCount new hazards on Radar',
            ),
            label: 'Radar',
          ),
          NavigationDestination(
            icon: BadgedNavIcon(
              key: const ValueKey('nav-badge-my-reports'),
              icon: const Icon(Icons.list_alt),
              count: myReportsBadge,
              semanticLabel: '$myReportsBadge updates in My Reports',
            ),
            label: 'My Reports',
          ),
          if (showDispatch)
            NavigationDestination(
              icon: BadgedNavIcon(
                key: const ValueKey('nav-badge-dispatch'),
                icon: const Icon(Icons.engineering_outlined),
                count: dispatchBadge,
                urgent: dispatchUrgent,
                semanticLabel: '$dispatchBadge actionable items in Dispatch',
              ),
              label: 'Dispatch',
            ),
          NavigationDestination(
            icon: BadgedNavIcon(
              key: const ValueKey('nav-badge-settings'),
              icon: const Icon(Icons.settings_outlined),
              count: settingsBadge,
              urgent: settingsUrgent,
              semanticLabel: '$settingsBadge reminders in Settings',
            ),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  Future<UserProfile> _signInStaff(String email, String password) async {
    final profile = await _s.session.signInStaff(email: email, password: password);
    if (mounted) {
      setState(() {
        _latest = profile;
        _tab = 0;
      });
      _watchProfile(profile);
      _watchMyReports(profile);
      _watchStaffStreams(profile);
      if (profile.isStaff) _success('Signed in as ${profile.tierTitle}.');
      unawaited(_syncAvatar(profile));
      await _runPostSignInGates(profile);
    }
    return profile;
  }

  Future<void> _signOutStaff() async {
    try {
      final profile = await _s.session.signOutStaff();
      if (!mounted) return;
      setState(() {
        _latest = profile;
        _tab = 0;
      });
      _watchProfile(profile);
      _watchMyReports(profile);
      _watchStaffStreams(profile);
      unawaited(_syncAvatar(profile));
      _success('Signed out. You are browsing as a guest.');
    } on StaffSignInFailed catch (failure) {
      _error(failure.message);
    } catch (_) {
      _error('Could not sign out. Try again.');
    }
  }
}

/// The top-bar account button: shows only the circular profile photo (or initials / guest icon).
class _AccountButton extends StatelessWidget {
  const _AccountButton({
    required this.name,
    required this.photo,
    required this.initialsFrom,
    required this.onPressed,
    this.badgeCount = 0,
    this.badgeUrgent = false,
  });

  final String name;
  final Uint8List? photo;

  /// The name used for initials, or null for the guest icon.
  final String? initialsFrom;
  final VoidCallback onPressed;
  final int badgeCount;
  final bool badgeUrgent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        button: true,
        label: 'Account: $name',
        excludeSemantics: true,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: context.palette.ink,
            shape: const CircleBorder(),
            padding: const EdgeInsets.all(6),
            minimumSize: Size.zero,
          ),
          child: BadgedNavIcon(
            key: const ValueKey('appbar-account-badge'),
            icon: UserAvatar(name: initialsFrom, photo: photo, size: 32),
            count: badgeCount,
            urgent: badgeUrgent,
          ),
        ),
      ),
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame({required this.body, this.account, this.onReport, this.bottom});

  final Widget? account;
  final Widget body;
  final VoidCallback? onReport;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const AppLogo.appBar(),
        actions: [?account],
      ),
      body: body,
      bottomNavigationBar: bottom,
      floatingActionButton: onReport == null
          ? null
          : FloatingActionButton.extended(
              onPressed: onReport,
              elevation: 0,
              focusElevation: 0,
              hoverElevation: 0,
              highlightElevation: 0,
              shape: const RoundedRectangleBorder(borderRadius: AppTheme.radiusMd),
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              icon: const Icon(Icons.add_alert_outlined, size: 20),
              label: const Text('Report hazard'),
            ),
    );
  }
}

class _WarnedBanner extends StatelessWidget {
  const _WarnedBanner({required this.onDismiss});

  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.riskMedium,
      padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Your account has a warning from a moderator. Further false reports can lead to a suspension.',
              // Fixed ink on the fixed amber fill, in light and dark mode.
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.ink),
            ),
          ),
          IconButton(
            tooltip: 'Dismiss warning',
            onPressed: onDismiss,
            icon: const Icon(Icons.close, color: AppColors.ink, size: 20),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry, this.detail});

  final VoidCallback onRetry;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const FeedbackMessage.error('Could not connect. Check your network and try again.'),
        if (detail != null) ...[
          const SizedBox(height: 12),
          SelectableText(
            detail!,
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
          ),
        ],
        const SizedBox(height: 16),
        ElevatedButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    );
  }
}
