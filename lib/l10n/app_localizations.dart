import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_id.dart';
import 'app_localizations_it.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_ko.dart';
import 'app_localizations_nl.dart';
import 'app_localizations_pl.dart';
import 'app_localizations_pt.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_th.dart';
import 'app_localizations_tr.dart';
import 'app_localizations_vi.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
    Locale('es'),
    Locale('fr'),
    Locale('id'),
    Locale('it'),
    Locale('ja'),
    Locale('ko'),
    Locale('nl'),
    Locale('pl'),
    Locale('pt'),
    Locale('ru'),
    Locale('th'),
    Locale('tr'),
    Locale('vi'),
    Locale('zh'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')
  ];

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navDiscover.
  ///
  /// In en, this message translates to:
  /// **'Explore'**
  String get navDiscover;

  /// No description provided for @navLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get navLibrary;

  /// No description provided for @navSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get navSearch;

  /// No description provided for @navSearchPage.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get navSearchPage;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @navProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

  /// No description provided for @actionPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get actionPlay;

  /// No description provided for @actionPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get actionPause;

  /// No description provided for @actionPlayAll.
  ///
  /// In en, this message translates to:
  /// **'Play All'**
  String get actionPlayAll;

  /// No description provided for @actionShuffle.
  ///
  /// In en, this message translates to:
  /// **'Shuffle'**
  String get actionShuffle;

  /// No description provided for @actionNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get actionNext;

  /// No description provided for @actionPrev.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get actionPrev;

  /// No description provided for @actionLike.
  ///
  /// In en, this message translates to:
  /// **'Like'**
  String get actionLike;

  /// No description provided for @actionUnlike.
  ///
  /// In en, this message translates to:
  /// **'Unlike'**
  String get actionUnlike;

  /// No description provided for @actionSaveAlbum.
  ///
  /// In en, this message translates to:
  /// **'Save Album'**
  String get actionSaveAlbum;

  /// No description provided for @actionSavePlaylist.
  ///
  /// In en, this message translates to:
  /// **'Save Playlist'**
  String get actionSavePlaylist;

  /// No description provided for @actionUnsave.
  ///
  /// In en, this message translates to:
  /// **'Remove from Library'**
  String get actionUnsave;

  /// No description provided for @actionFollow.
  ///
  /// In en, this message translates to:
  /// **'Follow'**
  String get actionFollow;

  /// No description provided for @actionFollowing.
  ///
  /// In en, this message translates to:
  /// **'Following'**
  String get actionFollowing;

  /// No description provided for @actionMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get actionMore;

  /// No description provided for @actionBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get actionBack;

  /// No description provided for @actionClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get actionClose;

  /// No description provided for @windowMinimize.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get windowMinimize;

  /// No description provided for @windowMaximize.
  ///
  /// In en, this message translates to:
  /// **'Maximize'**
  String get windowMaximize;

  /// No description provided for @windowRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore Down'**
  String get windowRestore;

  /// No description provided for @actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// No description provided for @actionConfirm.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get actionConfirm;

  /// No description provided for @actionClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get actionClear;

  /// No description provided for @actionClearShort.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get actionClearShort;

  /// No description provided for @actionRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get actionRetry;

  /// No description provided for @actionOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get actionOpen;

  /// No description provided for @actionSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get actionSave;

  /// No description provided for @actionSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get actionSaving;

  /// No description provided for @actionDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get actionDone;

  /// No description provided for @actionApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get actionApply;

  /// No description provided for @actionCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get actionCopy;

  /// No description provided for @actionReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get actionReset;

  /// No description provided for @actionAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get actionAdd;

  /// No description provided for @actionSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get actionSelect;

  /// No description provided for @actionAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get actionAll;

  /// No description provided for @actionCollapse.
  ///
  /// In en, this message translates to:
  /// **'Collapse'**
  String get actionCollapse;

  /// No description provided for @actionExpandAllCategories.
  ///
  /// In en, this message translates to:
  /// **'All Categories'**
  String get actionExpandAllCategories;

  /// No description provided for @actionPrevPage.
  ///
  /// In en, this message translates to:
  /// **'Previous Page'**
  String get actionPrevPage;

  /// No description provided for @actionNextPage.
  ///
  /// In en, this message translates to:
  /// **'Next Page'**
  String get actionNextPage;

  /// No description provided for @actionViewFullText.
  ///
  /// In en, this message translates to:
  /// **'Read More'**
  String get actionViewFullText;

  /// No description provided for @actionShow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get actionShow;

  /// No description provided for @actionHide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get actionHide;

  /// No description provided for @actionReload.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get actionReload;

  /// No description provided for @actionInstall.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get actionInstall;

  /// No description provided for @actionUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get actionUpdate;

  /// No description provided for @actionUninstall.
  ///
  /// In en, this message translates to:
  /// **'Uninstall'**
  String get actionUninstall;

  /// No description provided for @actionEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get actionEnable;

  /// No description provided for @actionSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get actionSignIn;

  /// No description provided for @actionSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get actionSignOut;

  /// No description provided for @actionManageSources.
  ///
  /// In en, this message translates to:
  /// **'Manage Sources'**
  String get actionManageSources;

  /// No description provided for @actionManagePlugins.
  ///
  /// In en, this message translates to:
  /// **'Manage Plugins'**
  String get actionManagePlugins;

  /// No description provided for @actionGoSearch.
  ///
  /// In en, this message translates to:
  /// **'Go to Search'**
  String get actionGoSearch;

  /// No description provided for @actionLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load More'**
  String get actionLoadMore;

  /// No description provided for @stateLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get stateLoading;

  /// No description provided for @stateLoadingShort.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get stateLoadingShort;

  /// No description provided for @stateLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load'**
  String get stateLoadFailed;

  /// No description provided for @stateCouldNotLoad.
  ///
  /// In en, this message translates to:
  /// **'Could not load'**
  String get stateCouldNotLoad;

  /// No description provided for @stateSigningIn.
  ///
  /// In en, this message translates to:
  /// **'Signing in…'**
  String get stateSigningIn;

  /// No description provided for @stateSigningInShort.
  ///
  /// In en, this message translates to:
  /// **'Signing in…'**
  String get stateSigningInShort;

  /// No description provided for @stateSignedIn.
  ///
  /// In en, this message translates to:
  /// **'Signed in'**
  String get stateSignedIn;

  /// No description provided for @stateNotSignedIn.
  ///
  /// In en, this message translates to:
  /// **'Not signed in'**
  String get stateNotSignedIn;

  /// No description provided for @stateNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get stateNone;

  /// No description provided for @statePleaseSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get statePleaseSelect;

  /// No description provided for @stateCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get stateCopied;

  /// No description provided for @stateSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get stateSaved;

  /// No description provided for @stateSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save: {error}'**
  String stateSaveFailed(Object error);

  /// No description provided for @miniShuffleOn.
  ///
  /// In en, this message translates to:
  /// **'Shuffle: On'**
  String get miniShuffleOn;

  /// No description provided for @miniRepeatOn.
  ///
  /// In en, this message translates to:
  /// **'Repeat All'**
  String get miniRepeatOn;

  /// No description provided for @miniRepeatOne.
  ///
  /// In en, this message translates to:
  /// **'Repeat One'**
  String get miniRepeatOne;

  /// No description provided for @miniRepeatOff.
  ///
  /// In en, this message translates to:
  /// **'Repeat Off'**
  String get miniRepeatOff;

  /// No description provided for @miniPip.
  ///
  /// In en, this message translates to:
  /// **'Mini player window'**
  String get miniPip;

  /// No description provided for @miniPipClose.
  ///
  /// In en, this message translates to:
  /// **'Close the mini player window'**
  String get miniPipClose;

  /// No description provided for @miniQueue.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get miniQueue;

  /// No description provided for @miniOpenNowPlaying.
  ///
  /// In en, this message translates to:
  /// **'Open Now Playing'**
  String get miniOpenNowPlaying;

  /// No description provided for @miniMute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get miniMute;

  /// No description provided for @npTitle.
  ///
  /// In en, this message translates to:
  /// **'Now Playing'**
  String get npTitle;

  /// No description provided for @npComments.
  ///
  /// In en, this message translates to:
  /// **'Comments'**
  String get npComments;

  /// No description provided for @npSimilar.
  ///
  /// In en, this message translates to:
  /// **'Similar'**
  String get npSimilar;

  /// No description provided for @npSimilarTo.
  ///
  /// In en, this message translates to:
  /// **'Similar to {title}'**
  String npSimilarTo(Object title);

  /// No description provided for @npNoSimilar.
  ///
  /// In en, this message translates to:
  /// **'No similar tracks found'**
  String get npNoSimilar;

  /// No description provided for @npUpNext.
  ///
  /// In en, this message translates to:
  /// **'Up Next'**
  String get npUpNext;

  /// No description provided for @npQueueEmpty.
  ///
  /// In en, this message translates to:
  /// **'No more tracks in queue'**
  String get npQueueEmpty;

  /// No description provided for @npFromPrefix.
  ///
  /// In en, this message translates to:
  /// **'From '**
  String get npFromPrefix;

  /// No description provided for @npViewAlbum.
  ///
  /// In en, this message translates to:
  /// **'Go to Album'**
  String get npViewAlbum;

  /// No description provided for @npViewArtist.
  ///
  /// In en, this message translates to:
  /// **'Go to Artist'**
  String get npViewArtist;

  /// No description provided for @menuPlayNext.
  ///
  /// In en, this message translates to:
  /// **'Play Next'**
  String get menuPlayNext;

  /// No description provided for @menuAddedNext.
  ///
  /// In en, this message translates to:
  /// **'Playing next'**
  String get menuAddedNext;

  /// No description provided for @menuAddToQueue.
  ///
  /// In en, this message translates to:
  /// **'Add to Queue'**
  String get menuAddToQueue;

  /// No description provided for @menuAddedToQueue.
  ///
  /// In en, this message translates to:
  /// **'Added to queue'**
  String get menuAddedToQueue;

  /// No description provided for @menuAddToPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Add to Playlist'**
  String get menuAddToPlaylist;

  /// No description provided for @menuCreatePlaylist.
  ///
  /// In en, this message translates to:
  /// **'New Playlist'**
  String get menuCreatePlaylist;

  /// No description provided for @menuPlaylistNamePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Playlist name'**
  String get menuPlaylistNamePlaceholder;

  /// No description provided for @menuCreateAndAdd.
  ///
  /// In en, this message translates to:
  /// **'Create & Add'**
  String get menuCreateAndAdd;

  /// No description provided for @menuPlaySimilar.
  ///
  /// In en, this message translates to:
  /// **'Play Similar Tracks'**
  String get menuPlaySimilar;

  /// No description provided for @menuDislike.
  ///
  /// In en, this message translates to:
  /// **'Dislike'**
  String get menuDislike;

  /// No description provided for @menuRemoveFromPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Remove from Playlist'**
  String get menuRemoveFromPlaylist;

  /// No description provided for @shortcutGroupPlayback.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get shortcutGroupPlayback;

  /// No description provided for @shortcutGroupUi.
  ///
  /// In en, this message translates to:
  /// **'Interface'**
  String get shortcutGroupUi;

  /// No description provided for @shortcutGroupMediaKeys.
  ///
  /// In en, this message translates to:
  /// **'Media Keys'**
  String get shortcutGroupMediaKeys;

  /// No description provided for @shortcutPlayPause.
  ///
  /// In en, this message translates to:
  /// **'Play / Pause'**
  String get shortcutPlayPause;

  /// No description provided for @shortcutSpaceKey.
  ///
  /// In en, this message translates to:
  /// **'Space'**
  String get shortcutSpaceKey;

  /// No description provided for @shortcutSeekForward.
  ///
  /// In en, this message translates to:
  /// **'Seek Forward 5s'**
  String get shortcutSeekForward;

  /// No description provided for @shortcutSeekBackward.
  ///
  /// In en, this message translates to:
  /// **'Seek Backward 5s'**
  String get shortcutSeekBackward;

  /// No description provided for @shortcutVolumeUp.
  ///
  /// In en, this message translates to:
  /// **'Volume Up'**
  String get shortcutVolumeUp;

  /// No description provided for @shortcutVolumeDown.
  ///
  /// In en, this message translates to:
  /// **'Volume Down'**
  String get shortcutVolumeDown;

  /// No description provided for @shortcutMute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get shortcutMute;

  /// No description provided for @shortcutRepeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat Mode'**
  String get shortcutRepeat;

  /// No description provided for @shortcutLikeCurrent.
  ///
  /// In en, this message translates to:
  /// **'Like Current Track'**
  String get shortcutLikeCurrent;

  /// No description provided for @shortcutDismissOverlay.
  ///
  /// In en, this message translates to:
  /// **'Close Now Playing / Dialog'**
  String get shortcutDismissOverlay;

  /// No description provided for @shortcutBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get shortcutBack;

  /// No description provided for @shortcutForward.
  ///
  /// In en, this message translates to:
  /// **'Forward'**
  String get shortcutForward;

  /// No description provided for @shortcutSwitchTab.
  ///
  /// In en, this message translates to:
  /// **'Switch Sidebar Tab'**
  String get shortcutSwitchTab;

  /// No description provided for @shortcutKeyRangeTo.
  ///
  /// In en, this message translates to:
  /// **'to'**
  String get shortcutKeyRangeTo;

  /// No description provided for @shortcutMediaKeysLabel.
  ///
  /// In en, this message translates to:
  /// **'Keyboard media keys & headphone buttons'**
  String get shortcutMediaKeysLabel;

  /// No description provided for @shortcutTypingHintMac.
  ///
  /// In en, this message translates to:
  /// **'While typing, only ⌘F and Esc are active'**
  String get shortcutTypingHintMac;

  /// No description provided for @shortcutTypingHintOther.
  ///
  /// In en, this message translates to:
  /// **'While typing, only Ctrl+F and Esc are active'**
  String get shortcutTypingHintOther;

  /// No description provided for @menuBarSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings…'**
  String get menuBarSettings;

  /// No description provided for @menuBarView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get menuBarView;

  /// No description provided for @menuBarWindow.
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get menuBarWindow;

  /// No description provided for @swatchLilac.
  ///
  /// In en, this message translates to:
  /// **'Lilac'**
  String get swatchLilac;

  /// No description provided for @swatchSky.
  ///
  /// In en, this message translates to:
  /// **'Sky'**
  String get swatchSky;

  /// No description provided for @swatchMint.
  ///
  /// In en, this message translates to:
  /// **'Mint'**
  String get swatchMint;

  /// No description provided for @swatchSun.
  ///
  /// In en, this message translates to:
  /// **'Sun'**
  String get swatchSun;

  /// No description provided for @swatchRose.
  ///
  /// In en, this message translates to:
  /// **'Rose'**
  String get swatchRose;

  /// No description provided for @swatchFlame.
  ///
  /// In en, this message translates to:
  /// **'Flame'**
  String get swatchFlame;

  /// No description provided for @settingsGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsGeneral;

  /// No description provided for @settingsShortcuts.
  ///
  /// In en, this message translates to:
  /// **'Shortcuts'**
  String get settingsShortcuts;

  /// No description provided for @settingsPlugins.
  ///
  /// In en, this message translates to:
  /// **'Plugins'**
  String get settingsPlugins;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @settingsAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get settingsAccount;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @accountCurrentUser.
  ///
  /// In en, this message translates to:
  /// **'Current User'**
  String get accountCurrentUser;

  /// No description provided for @accountUserId.
  ///
  /// In en, this message translates to:
  /// **'User ID: {id}'**
  String accountUserId(Object id);

  /// No description provided for @accountChangePassword.
  ///
  /// In en, this message translates to:
  /// **'Change Password'**
  String get accountChangePassword;

  /// No description provided for @accountNewPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'New password (min 12 characters)'**
  String get accountNewPasswordHint;

  /// No description provided for @accountConfirmPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Confirm new password'**
  String get accountConfirmPasswordHint;

  /// No description provided for @accountPasswordTooShort.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 12 characters'**
  String get accountPasswordTooShort;

  /// No description provided for @accountPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get accountPasswordMismatch;

  /// No description provided for @accountPasswordChanged.
  ///
  /// In en, this message translates to:
  /// **'Password changed successfully'**
  String get accountPasswordChanged;

  /// No description provided for @accountAdminRequired.
  ///
  /// In en, this message translates to:
  /// **'Admin account required'**
  String get accountAdminRequired;

  /// No description provided for @accountAdminRequiredHint.
  ///
  /// In en, this message translates to:
  /// **'Only administrators can change passwords.'**
  String get accountAdminRequiredHint;

  /// No description provided for @settingsLyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics'**
  String get settingsLyrics;

  /// No description provided for @settingsPlayback.
  ///
  /// In en, this message translates to:
  /// **'Playback'**
  String get settingsPlayback;

  /// No description provided for @settingsStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get settingsStorage;

  /// No description provided for @settingsAccentColor.
  ///
  /// In en, this message translates to:
  /// **'Accent Color'**
  String get settingsAccentColor;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsLibraryDefaultPage.
  ///
  /// In en, this message translates to:
  /// **'Default Library Page'**
  String get settingsLibraryDefaultPage;

  /// No description provided for @langSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow System'**
  String get langSystem;

  /// No description provided for @settingsMiniLyric.
  ///
  /// In en, this message translates to:
  /// **'Always show lyrics in mini player'**
  String get settingsMiniLyric;

  /// No description provided for @settingsKeepRunning.
  ///
  /// In en, this message translates to:
  /// **'Keep running after closing window'**
  String get settingsKeepRunning;

  /// No description provided for @settingsTrackChangeNotification.
  ///
  /// In en, this message translates to:
  /// **'Notify on track change'**
  String get settingsTrackChangeNotification;

  /// No description provided for @trayShowWindow.
  ///
  /// In en, this message translates to:
  /// **'Show window'**
  String get trayShowWindow;

  /// No description provided for @trayQuit.
  ///
  /// In en, this message translates to:
  /// **'Quit'**
  String get trayQuit;

  /// No description provided for @settingsDynamicIsland.
  ///
  /// In en, this message translates to:
  /// **'Dynamic Island'**
  String get settingsDynamicIsland;

  /// No description provided for @settingsDynamicIslandHint.
  ///
  /// In en, this message translates to:
  /// **'Show what\'s playing around the notch at the top of the screen; hover to expand the controls'**
  String get settingsDynamicIslandHint;

  /// No description provided for @aboutDownloadVersion.
  ///
  /// In en, this message translates to:
  /// **'Download {version}'**
  String aboutDownloadVersion(Object version);

  /// No description provided for @aboutChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get aboutChecking;

  /// No description provided for @aboutCheckUpdate.
  ///
  /// In en, this message translates to:
  /// **'Check for Updates'**
  String get aboutCheckUpdate;

  /// No description provided for @aboutVersionPort.
  ///
  /// In en, this message translates to:
  /// **'Version {version} (web/NAS port)'**
  String aboutVersionPort(Object version);

  /// No description provided for @aboutSourcePort.
  ///
  /// In en, this message translates to:
  /// **'Source code (web port) · based on upstream YesPlayMusic'**
  String get aboutSourcePort;

  /// No description provided for @aboutAutoCheck.
  ///
  /// In en, this message translates to:
  /// **'Check for updates automatically'**
  String get aboutAutoCheck;

  /// No description provided for @aboutAnalytics.
  ///
  /// In en, this message translates to:
  /// **'Send anonymous usage statistics'**
  String get aboutAnalytics;

  /// No description provided for @aboutSourceAndFeedback.
  ///
  /// In en, this message translates to:
  /// **'Source Code & Feedback'**
  String get aboutSourceAndFeedback;

  /// No description provided for @aboutVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String aboutVersion(Object version);

  /// No description provided for @aboutLogs.
  ///
  /// In en, this message translates to:
  /// **'Log Files'**
  String get aboutLogs;

  /// No description provided for @aboutLogsHint.
  ///
  /// In en, this message translates to:
  /// **'Attach when reporting a problem'**
  String get aboutLogsHint;

  /// No description provided for @aboutOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open Folder'**
  String get aboutOpenFolder;

  /// No description provided for @aboutOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get aboutOpen;

  /// No description provided for @updaterNewVersion.
  ///
  /// In en, this message translates to:
  /// **'New version {version} available'**
  String updaterNewVersion(Object version);

  /// No description provided for @updaterUpToDate.
  ///
  /// In en, this message translates to:
  /// **'You are up to date'**
  String get updaterUpToDate;

  /// No description provided for @updaterCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to check for updates'**
  String get updaterCheckFailed;

  /// No description provided for @storageClearTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear {size} of cache?'**
  String storageClearTitle(Object size);

  /// No description provided for @storageClearMessage.
  ///
  /// In en, this message translates to:
  /// **'All cached data will be cleared\nand fetched again when needed.'**
  String get storageClearMessage;

  /// No description provided for @storageCleared.
  ///
  /// In en, this message translates to:
  /// **'Cleared {size} of cache'**
  String storageCleared(Object size);

  /// No description provided for @storageDiskTotal.
  ///
  /// In en, this message translates to:
  /// **'/ {total} total'**
  String storageDiskTotal(Object total);

  /// No description provided for @storageFree.
  ///
  /// In en, this message translates to:
  /// **'Free {free}'**
  String storageFree(Object free);

  /// No description provided for @storageOther.
  ///
  /// In en, this message translates to:
  /// **'Other {size}'**
  String storageOther(Object size);

  /// No description provided for @storageLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library {count} tracks · {size}'**
  String storageLibrary(Object count, Object size);

  /// No description provided for @storageAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio {size}'**
  String storageAudio(Object size);

  /// No description provided for @storageImage.
  ///
  /// In en, this message translates to:
  /// **'Images {size}'**
  String storageImage(Object size);

  /// No description provided for @storageClearing.
  ///
  /// In en, this message translates to:
  /// **'Clearing…'**
  String get storageClearing;

  /// No description provided for @storageClearCache.
  ///
  /// In en, this message translates to:
  /// **'Clear Cache'**
  String get storageClearCache;

  /// No description provided for @sourceMusicSource.
  ///
  /// In en, this message translates to:
  /// **'Music Source'**
  String get sourceMusicSource;

  /// No description provided for @sourceLocal.
  ///
  /// In en, this message translates to:
  /// **'Local Music'**
  String get sourceLocal;

  /// No description provided for @sourceLocalDesc.
  ///
  /// In en, this message translates to:
  /// **'Play audio files stored on your computer'**
  String get sourceLocalDesc;

  /// No description provided for @sourceBuiltIn.
  ///
  /// In en, this message translates to:
  /// **'Built-in'**
  String get sourceBuiltIn;

  /// No description provided for @sourceInUse.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get sourceInUse;

  /// No description provided for @sourceScanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning…'**
  String get sourceScanning;

  /// No description provided for @sourceNoFolders.
  ///
  /// In en, this message translates to:
  /// **'No folders added'**
  String get sourceNoFolders;

  /// No description provided for @sourceFolderAlbums.
  ///
  /// In en, this message translates to:
  /// **'{folders} folders, {albums} albums'**
  String sourceFolderAlbums(Object folders, Object albums);

  /// No description provided for @sourceAddFolderEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Add Music Folder…'**
  String get sourceAddFolderEllipsis;

  /// No description provided for @sourceAddFolder.
  ///
  /// In en, this message translates to:
  /// **'Add Folder'**
  String get sourceAddFolder;

  /// No description provided for @sourceAddMusicFolder.
  ///
  /// In en, this message translates to:
  /// **'Add Music Folder'**
  String get sourceAddMusicFolder;

  /// No description provided for @sourceRescan.
  ///
  /// In en, this message translates to:
  /// **'Rescan'**
  String get sourceRescan;

  /// No description provided for @sourceMusicFolders.
  ///
  /// In en, this message translates to:
  /// **'Music Folders'**
  String get sourceMusicFolders;

  /// No description provided for @sourceNoFoldersAdded.
  ///
  /// In en, this message translates to:
  /// **'No music folders added yet'**
  String get sourceNoFoldersAdded;

  /// No description provided for @sourceOpenInFileManager.
  ///
  /// In en, this message translates to:
  /// **'Open in File Manager'**
  String get sourceOpenInFileManager;

  /// No description provided for @sourceShowInFileManager.
  ///
  /// In en, this message translates to:
  /// **'Show in File Manager'**
  String get sourceShowInFileManager;

  /// No description provided for @sourceStopScanningFolder.
  ///
  /// In en, this message translates to:
  /// **'Stop scanning this folder'**
  String get sourceStopScanningFolder;

  /// No description provided for @sourceSwitchedTo.
  ///
  /// In en, this message translates to:
  /// **'Switched to \"{name}\"'**
  String sourceSwitchedTo(Object name);

  /// No description provided for @sourceFolderAlreadyScanned.
  ///
  /// In en, this message translates to:
  /// **'This folder is already being scanned'**
  String get sourceFolderAlreadyScanned;

  /// No description provided for @sourceNoMusicFound.
  ///
  /// In en, this message translates to:
  /// **'No music found'**
  String get sourceNoMusicFound;

  /// No description provided for @sourceScanningCount.
  ///
  /// In en, this message translates to:
  /// **'Scanning… {count, plural, =1{1 song} other{{count} songs}}'**
  String sourceScanningCount(num count);

  /// No description provided for @sourceFoldersUnreadable.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 folder couldn\'t be read and was skipped} other{{count} folders couldn\'t be read and were skipped}}'**
  String sourceFoldersUnreadable(num count);

  /// No description provided for @sourceFolderUnreadable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t be read, skipped'**
  String get sourceFolderUnreadable;

  /// No description provided for @sourceCancelScan.
  ///
  /// In en, this message translates to:
  /// **'Cancel Scan'**
  String get sourceCancelScan;

  /// No description provided for @sourceNotFound.
  ///
  /// In en, this message translates to:
  /// **'Music source not found'**
  String get sourceNotFound;

  /// No description provided for @pluginsLoadedToast.
  ///
  /// In en, this message translates to:
  /// **'Loaded {count} plugins'**
  String pluginsLoadedToast(Object count);

  /// No description provided for @pluginFind.
  ///
  /// In en, this message translates to:
  /// **'Find Plugins'**
  String get pluginFind;

  /// No description provided for @pluginInstallTitle.
  ///
  /// In en, this message translates to:
  /// **'Install Plugin'**
  String get pluginInstallTitle;

  /// No description provided for @pluginTabInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get pluginTabInstalled;

  /// No description provided for @pluginTabOfficial.
  ///
  /// In en, this message translates to:
  /// **'Official'**
  String get pluginTabOfficial;

  /// No description provided for @pluginOpenDir.
  ///
  /// In en, this message translates to:
  /// **'Open Plugins Folder'**
  String get pluginOpenDir;

  /// No description provided for @pluginThirdPartyHint.
  ///
  /// In en, this message translates to:
  /// **'Third-party plugins are maintained by their respective authors'**
  String get pluginThirdPartyHint;

  /// No description provided for @pluginDevDocs.
  ///
  /// In en, this message translates to:
  /// **'Plugin Documentation ›'**
  String get pluginDevDocs;

  /// No description provided for @pluginComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get pluginComingSoon;

  /// No description provided for @pluginInstallFromLink.
  ///
  /// In en, this message translates to:
  /// **'Install from Link'**
  String get pluginInstallFromLink;

  /// No description provided for @pluginInstallFromLinkHint.
  ///
  /// In en, this message translates to:
  /// **'GitHub repository, Release, or .zip'**
  String get pluginInstallFromLinkHint;

  /// No description provided for @pluginUninstallTitle.
  ///
  /// In en, this message translates to:
  /// **'Uninstall \"{name}\"?'**
  String pluginUninstallTitle(Object name);

  /// No description provided for @pluginUninstallMessage.
  ///
  /// In en, this message translates to:
  /// **'Plugin settings and sign-in data will be deleted'**
  String get pluginUninstallMessage;

  /// No description provided for @pluginUninstalled.
  ///
  /// In en, this message translates to:
  /// **'Uninstalled \"{name}\"'**
  String pluginUninstalled(Object name);

  /// No description provided for @pluginUpdateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Update available: {version}'**
  String pluginUpdateAvailable(Object version);

  /// No description provided for @pluginNeedSetting.
  ///
  /// In en, this message translates to:
  /// **'Requires {field}'**
  String pluginNeedSetting(Object field);

  /// No description provided for @pluginSignedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {name}'**
  String pluginSignedInAs(Object name);

  /// No description provided for @pluginDisabledToast.
  ///
  /// In en, this message translates to:
  /// **'Disabled \"{name}\"'**
  String pluginDisabledToast(Object name);

  /// No description provided for @pluginEnabledToast.
  ///
  /// In en, this message translates to:
  /// **'Enabled \"{name}\"'**
  String pluginEnabledToast(Object name);

  /// No description provided for @pluginHasUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get pluginHasUpdate;

  /// No description provided for @pluginSignInAccount.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get pluginSignInAccount;

  /// No description provided for @pluginSettingsEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Plugin Settings…'**
  String get pluginSettingsEllipsis;

  /// No description provided for @pluginDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable Plugin'**
  String get pluginDisable;

  /// No description provided for @pluginReload.
  ///
  /// In en, this message translates to:
  /// **'Reload Plugins'**
  String get pluginReload;

  /// No description provided for @pluginUninstallEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Uninstall Plugin…'**
  String get pluginUninstallEllipsis;

  /// No description provided for @pluginDeleteEllipsis.
  ///
  /// In en, this message translates to:
  /// **'Delete Plugin…'**
  String get pluginDeleteEllipsis;

  /// No description provided for @pluginDisabledBadge.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get pluginDisabledBadge;

  /// No description provided for @pluginNotLoadedBadge.
  ///
  /// In en, this message translates to:
  /// **'Not Loaded'**
  String get pluginNotLoadedBadge;

  /// No description provided for @pluginNotLoadedStatus.
  ///
  /// In en, this message translates to:
  /// **'Plugin failed to load'**
  String get pluginNotLoadedStatus;

  /// No description provided for @pluginEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No plugins installed'**
  String get pluginEmptyTitle;

  /// No description provided for @pluginEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Install via GitHub link'**
  String get pluginEmptyHint;

  /// No description provided for @pluginSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Plugin Settings'**
  String get pluginSettingsTitle;

  /// No description provided for @pluginTestConnection.
  ///
  /// In en, this message translates to:
  /// **'Test Connection'**
  String get pluginTestConnection;

  /// No description provided for @pluginTesting.
  ///
  /// In en, this message translates to:
  /// **'Testing…'**
  String get pluginTesting;

  /// No description provided for @pluginTestOk.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get pluginTestOk;

  /// No description provided for @pluginSectionAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get pluginSectionAccount;

  /// No description provided for @pluginSectionCapabilities.
  ///
  /// In en, this message translates to:
  /// **'Capabilities'**
  String get pluginSectionCapabilities;

  /// No description provided for @pluginSectionPermissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get pluginSectionPermissions;

  /// No description provided for @pluginDisabledHint.
  ///
  /// In en, this message translates to:
  /// **'Plugin is disabled. Enable to take effect'**
  String get pluginDisabledHint;

  /// No description provided for @pluginUninstallBtn.
  ///
  /// In en, this message translates to:
  /// **'Uninstall Plugin'**
  String get pluginUninstallBtn;

  /// No description provided for @pluginSignInSyncHint.
  ///
  /// In en, this message translates to:
  /// **'Sign in to sync favorites and playlists'**
  String get pluginSignInSyncHint;

  /// No description provided for @pluginGetIt.
  ///
  /// In en, this message translates to:
  /// **'Get ›'**
  String get pluginGetIt;

  /// No description provided for @pluginUpdatedToast.
  ///
  /// In en, this message translates to:
  /// **'Updated \"{name}\"'**
  String pluginUpdatedToast(Object name);

  /// No description provided for @pluginInstalledToast.
  ///
  /// In en, this message translates to:
  /// **'Installed \"{name}\"'**
  String pluginInstalledToast(Object name);

  /// No description provided for @pluginInstallFailed.
  ///
  /// In en, this message translates to:
  /// **'Installation failed: {error}'**
  String pluginInstallFailed(Object error);

  /// No description provided for @pluginInstallPrompt.
  ///
  /// In en, this message translates to:
  /// **'Paste a GitHub repository URL\nor a plugin download link'**
  String get pluginInstallPrompt;

  /// No description provided for @pluginInstallPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'github.com/owner/repo'**
  String get pluginInstallPlaceholder;

  /// No description provided for @pluginInstallSupportHint.
  ///
  /// In en, this message translates to:
  /// **'Supports GitHub repositories, Releases, plugin.json, and .zip links'**
  String get pluginInstallSupportHint;

  /// No description provided for @pluginReading.
  ///
  /// In en, this message translates to:
  /// **'Reading…'**
  String get pluginReading;

  /// No description provided for @pluginNextStep.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get pluginNextStep;

  /// No description provided for @pluginInstallFromLocal.
  ///
  /// In en, this message translates to:
  /// **'Install from a folder on the server…'**
  String get pluginInstallFromLocal;

  /// No description provided for @pluginPublishedAgo.
  ///
  /// In en, this message translates to:
  /// **', published {ago}'**
  String pluginPublishedAgo(Object ago);

  /// No description provided for @pluginLocalFolder.
  ///
  /// In en, this message translates to:
  /// **'Local folder'**
  String get pluginLocalFolder;

  /// No description provided for @pluginLatestCode.
  ///
  /// In en, this message translates to:
  /// **'Latest code'**
  String get pluginLatestCode;

  /// No description provided for @pluginInstalledVersion.
  ///
  /// In en, this message translates to:
  /// **'Installed {version}'**
  String pluginInstalledVersion(Object version);

  /// No description provided for @pluginPermissionsNeeded.
  ///
  /// In en, this message translates to:
  /// **'Required Permissions'**
  String get pluginPermissionsNeeded;

  /// No description provided for @pluginPermNoNetwork.
  ///
  /// In en, this message translates to:
  /// **'No network access'**
  String get pluginPermNoNetwork;

  /// No description provided for @pluginPermNoNetworkDetail.
  ///
  /// In en, this message translates to:
  /// **'Does not connect to any website'**
  String get pluginPermNoNetworkDetail;

  /// No description provided for @pluginPermAnyWebsite.
  ///
  /// In en, this message translates to:
  /// **'Any website'**
  String get pluginPermAnyWebsite;

  /// No description provided for @pluginPermAnyWebsiteDetail.
  ///
  /// In en, this message translates to:
  /// **'Can connect to any website'**
  String get pluginPermAnyWebsiteDetail;

  /// No description provided for @pluginPermAnyWebsiteFull.
  ///
  /// In en, this message translates to:
  /// **'Can access any website'**
  String get pluginPermAnyWebsiteFull;

  /// No description provided for @pluginPermNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network access'**
  String get pluginPermNetwork;

  /// No description provided for @pluginPermSignInDetail.
  ///
  /// In en, this message translates to:
  /// **'Opens a sign-in page and reads cookies after sign-in'**
  String get pluginPermSignInDetail;

  /// No description provided for @pluginPermProcess.
  ///
  /// In en, this message translates to:
  /// **'Run local programs'**
  String get pluginPermProcess;

  /// No description provided for @pluginPermProcessBadge.
  ///
  /// In en, this message translates to:
  /// **'Requires permission'**
  String get pluginPermProcessBadge;

  /// No description provided for @pluginPermProcessDetail.
  ///
  /// In en, this message translates to:
  /// **'{programs}. Off by default; can be enabled in plugin settings'**
  String pluginPermProcessDetail(Object programs);

  /// No description provided for @pluginPermIpc.
  ///
  /// In en, this message translates to:
  /// **'Connect to local apps'**
  String get pluginPermIpc;

  /// No description provided for @pluginPermIpcDetail.
  ///
  /// In en, this message translates to:
  /// **'Talks to other apps on this computer: {names}'**
  String pluginPermIpcDetail(Object names);

  /// No description provided for @pluginPermStorage.
  ///
  /// In en, this message translates to:
  /// **'Local storage'**
  String get pluginPermStorage;

  /// No description provided for @pluginPermStorageDetail.
  ///
  /// In en, this message translates to:
  /// **'Stores settings, sign-in state, and cache'**
  String get pluginPermStorageDetail;

  /// No description provided for @pluginCapabilitiesProvided.
  ///
  /// In en, this message translates to:
  /// **'Capabilities'**
  String get pluginCapabilitiesProvided;

  /// No description provided for @pluginNavIconHint.
  ///
  /// In en, this message translates to:
  /// **'Items with icons are added to the sidebar'**
  String get pluginNavIconHint;

  /// No description provided for @pluginTrustHint.
  ///
  /// In en, this message translates to:
  /// **'Only install plugins from sources you trust'**
  String get pluginTrustHint;

  /// No description provided for @pluginInstalling.
  ///
  /// In en, this message translates to:
  /// **'Installing…'**
  String get pluginInstalling;

  /// No description provided for @pluginYourServer.
  ///
  /// In en, this message translates to:
  /// **'your configured server'**
  String get pluginYourServer;

  /// No description provided for @pluginCanAccessHosts.
  ///
  /// In en, this message translates to:
  /// **'Accesses {hosts}'**
  String pluginCanAccessHosts(Object hosts);

  /// No description provided for @pluginCanAccessHostsMore.
  ///
  /// In en, this message translates to:
  /// **'Accesses {hosts} and {count} total'**
  String pluginCanAccessHostsMore(Object hosts, Object count);

  /// No description provided for @pluginOnlyYourServer.
  ///
  /// In en, this message translates to:
  /// **'Only accesses the server configured in settings'**
  String get pluginOnlyYourServer;

  /// No description provided for @pluginAndYourServer.
  ///
  /// In en, this message translates to:
  /// **'{hosts}, and the server configured in settings'**
  String pluginAndYourServer(Object hosts);

  /// No description provided for @pluginAnyProgram.
  ///
  /// In en, this message translates to:
  /// **'Any local program'**
  String get pluginAnyProgram;

  /// No description provided for @officialJellyfinDesc.
  ///
  /// In en, this message translates to:
  /// **'Connect to a Jellyfin server'**
  String get officialJellyfinDesc;

  /// No description provided for @officialPlexDesc.
  ///
  /// In en, this message translates to:
  /// **'Connect to Plex Media Server'**
  String get officialPlexDesc;

  /// No description provided for @officialSubsonicDesc.
  ///
  /// In en, this message translates to:
  /// **'Connect to Navidrome and other Subsonic servers'**
  String get officialSubsonicDesc;

  /// No description provided for @officialEmbyDesc.
  ///
  /// In en, this message translates to:
  /// **'Connect to an Emby server'**
  String get officialEmbyDesc;

  /// No description provided for @officialLastfmDesc.
  ///
  /// In en, this message translates to:
  /// **'Scrobble what you listen to'**
  String get officialLastfmDesc;

  /// No description provided for @officialListenbrainzDesc.
  ///
  /// In en, this message translates to:
  /// **'Scrobble to ListenBrainz or a self-hosted server'**
  String get officialListenbrainzDesc;

  /// No description provided for @officialDiscordDesc.
  ///
  /// In en, this message translates to:
  /// **'Show what you\'re listening to on Discord'**
  String get officialDiscordDesc;

  /// No description provided for @officialWebdavDesc.
  ///
  /// In en, this message translates to:
  /// **'Play music from WebDAV servers such as a NAS, Nextcloud or OpenList'**
  String get officialWebdavDesc;

  /// No description provided for @capSuggest.
  ///
  /// In en, this message translates to:
  /// **'Suggestions'**
  String get capSuggest;

  /// No description provided for @capLyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics'**
  String get capLyrics;

  /// No description provided for @capPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Playlists'**
  String get capPlaylist;

  /// No description provided for @capEditPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Edit Playlists'**
  String get capEditPlaylist;

  /// No description provided for @capFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get capFavorites;

  /// No description provided for @capAlbum.
  ///
  /// In en, this message translates to:
  /// **'Albums'**
  String get capAlbum;

  /// No description provided for @capArtist.
  ///
  /// In en, this message translates to:
  /// **'Artists'**
  String get capArtist;

  /// No description provided for @capRadio.
  ///
  /// In en, this message translates to:
  /// **'Radio'**
  String get capRadio;

  /// No description provided for @capSimilar.
  ///
  /// In en, this message translates to:
  /// **'Similar'**
  String get capSimilar;

  /// No description provided for @capHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get capHistory;

  /// No description provided for @capScrobble.
  ///
  /// In en, this message translates to:
  /// **'Scrobbling'**
  String get capScrobble;

  /// No description provided for @capPlaybackStatus.
  ///
  /// In en, this message translates to:
  /// **'Playback Status'**
  String get capPlaybackStatus;

  /// No description provided for @capDislike.
  ///
  /// In en, this message translates to:
  /// **'Dislike'**
  String get capDislike;

  /// No description provided for @capTrackMenu.
  ///
  /// In en, this message translates to:
  /// **'Track Menu'**
  String get capTrackMenu;

  /// No description provided for @mcpPortRangeError.
  ///
  /// In en, this message translates to:
  /// **'Port must be between 1024 and 65535'**
  String get mcpPortRangeError;

  /// No description provided for @mcpPortUpdated.
  ///
  /// In en, this message translates to:
  /// **'Port updated to {port}'**
  String mcpPortUpdated(Object port);

  /// No description provided for @mcpCopiedLabel.
  ///
  /// In en, this message translates to:
  /// **'Copied {label}'**
  String mcpCopiedLabel(Object label);

  /// No description provided for @mcpRunning.
  ///
  /// In en, this message translates to:
  /// **'Running · {url}'**
  String mcpRunning(Object url);

  /// No description provided for @mcpStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get mcpStopped;

  /// No description provided for @mcpEnableLocal.
  ///
  /// In en, this message translates to:
  /// **'Enable Local MCP Server'**
  String get mcpEnableLocal;

  /// No description provided for @mcpEnableHint.
  ///
  /// In en, this message translates to:
  /// **'Listens only on 127.0.0.1 for external AI clients to control playback and search'**
  String get mcpEnableHint;

  /// No description provided for @mcpSessions.
  ///
  /// In en, this message translates to:
  /// **'{count} sessions'**
  String mcpSessions(Object count);

  /// No description provided for @mcpListenPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get mcpListenPort;

  /// No description provided for @mcpPortHint.
  ///
  /// In en, this message translates to:
  /// **'Default 18888 (Streamable HTTP)'**
  String get mcpPortHint;

  /// No description provided for @mcpLazyMode.
  ///
  /// In en, this message translates to:
  /// **'MCP Lazy-Loading Mode'**
  String get mcpLazyMode;

  /// No description provided for @mcpLazyHintOn.
  ///
  /// In en, this message translates to:
  /// **'Initially exposes {core} core tools + {lazy} extended tools on demand'**
  String mcpLazyHintOn(Object core, Object lazy);

  /// No description provided for @mcpLazyHintOff.
  ///
  /// In en, this message translates to:
  /// **'Exposes all {total} tools supported by the current source'**
  String mcpLazyHintOff(Object total);

  /// No description provided for @mcpReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Read-Only Safe Mode'**
  String get mcpReadOnly;

  /// No description provided for @mcpReadOnlyHint.
  ///
  /// In en, this message translates to:
  /// **'Blocks write actions such as editing playlists, commenting, and liking'**
  String get mcpReadOnlyHint;

  /// No description provided for @mcpAuthSection.
  ///
  /// In en, this message translates to:
  /// **'Authentication'**
  String get mcpAuthSection;

  /// No description provided for @mcpRequireToken.
  ///
  /// In en, this message translates to:
  /// **'Require Bearer Token'**
  String get mcpRequireToken;

  /// No description provided for @mcpRequireTokenHint.
  ///
  /// In en, this message translates to:
  /// **'Clients must send Authorization: Bearer <token> header'**
  String get mcpRequireTokenHint;

  /// No description provided for @mcpHttpConfigTitle.
  ///
  /// In en, this message translates to:
  /// **'Client Configuration (Streamable HTTP)'**
  String get mcpHttpConfigTitle;

  /// No description provided for @mcpHttpConfigDesc.
  ///
  /// In en, this message translates to:
  /// **'For HTTP MCP clients such as Antigravity, Cursor, and Claude:'**
  String get mcpHttpConfigDesc;

  /// No description provided for @mcpCopyHttpConfig.
  ///
  /// In en, this message translates to:
  /// **'Copy HTTP Config'**
  String get mcpCopyHttpConfig;

  /// No description provided for @mcpHttpConfigLabel.
  ///
  /// In en, this message translates to:
  /// **'Streamable HTTP config'**
  String get mcpHttpConfigLabel;

  /// No description provided for @mcpStdioConfigTitle.
  ///
  /// In en, this message translates to:
  /// **'Stdio Bridge Configuration (Auto-Wake)'**
  String get mcpStdioConfigTitle;

  /// No description provided for @mcpStdioConfigDesc.
  ///
  /// In en, this message translates to:
  /// **'For stdio-only clients; automatically wakes the app in the background if not running:'**
  String get mcpStdioConfigDesc;

  /// No description provided for @mcpCopyStdioConfig.
  ///
  /// In en, this message translates to:
  /// **'Copy Stdio Bridge Config'**
  String get mcpCopyStdioConfig;

  /// No description provided for @mcpStdioConfigLabel.
  ///
  /// In en, this message translates to:
  /// **'Stdio bridge config'**
  String get mcpStdioConfigLabel;

  /// No description provided for @mcpPortStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to start on port {port}: {error}'**
  String mcpPortStartFailed(Object port, Object error);

  /// No description provided for @tabSongs.
  ///
  /// In en, this message translates to:
  /// **'Songs'**
  String get tabSongs;

  /// No description provided for @tabAlbums.
  ///
  /// In en, this message translates to:
  /// **'Albums'**
  String get tabAlbums;

  /// No description provided for @tabPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Playlists'**
  String get tabPlaylists;

  /// No description provided for @tabArtists.
  ///
  /// In en, this message translates to:
  /// **'Artists'**
  String get tabArtists;

  /// No description provided for @tabArtistSearch.
  ///
  /// In en, this message translates to:
  /// **'Artists'**
  String get tabArtistSearch;

  /// No description provided for @sortTitleAZ.
  ///
  /// In en, this message translates to:
  /// **'Title A-Z'**
  String get sortTitleAZ;

  /// No description provided for @sortReleaseDate.
  ///
  /// In en, this message translates to:
  /// **'Release Date'**
  String get sortReleaseDate;

  /// No description provided for @sortDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get sortDefault;

  /// No description provided for @sortAlbumAZ.
  ///
  /// In en, this message translates to:
  /// **'Album A-Z'**
  String get sortAlbumAZ;

  /// No description provided for @libraryEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your library is empty'**
  String get libraryEmptyTitle;

  /// No description provided for @libraryAddSource.
  ///
  /// In en, this message translates to:
  /// **'Add Music Source'**
  String get libraryAddSource;

  /// No description provided for @libraryNoAlbums.
  ///
  /// In en, this message translates to:
  /// **'No albums yet'**
  String get libraryNoAlbums;

  /// No description provided for @libraryNoSongs.
  ///
  /// In en, this message translates to:
  /// **'No songs yet'**
  String get libraryNoSongs;

  /// No description provided for @libraryLiked.
  ///
  /// In en, this message translates to:
  /// **'Liked Songs'**
  String get libraryLiked;

  /// No description provided for @libraryNoPlaylists.
  ///
  /// In en, this message translates to:
  /// **'No playlists yet'**
  String get libraryNoPlaylists;

  /// No description provided for @libraryNoArtists.
  ///
  /// In en, this message translates to:
  /// **'No artists yet'**
  String get libraryNoArtists;

  /// No description provided for @libraryEarlier.
  ///
  /// In en, this message translates to:
  /// **'Earlier'**
  String get libraryEarlier;

  /// No description provided for @libraryCreatedByMe.
  ///
  /// In en, this message translates to:
  /// **'Created by Me'**
  String get libraryCreatedByMe;

  /// No description provided for @libraryCollected.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get libraryCollected;

  /// No description provided for @countTracks.
  ///
  /// In en, this message translates to:
  /// **'{count} tracks'**
  String countTracks(Object count);

  /// No description provided for @countSongs.
  ///
  /// In en, this message translates to:
  /// **'{count} songs'**
  String countSongs(Object count);

  /// No description provided for @countAlbums.
  ///
  /// In en, this message translates to:
  /// **'{count} albums'**
  String countAlbums(Object count);

  /// No description provided for @countPlays.
  ///
  /// In en, this message translates to:
  /// **'{count} plays'**
  String countPlays(Object count);

  /// No description provided for @countComments.
  ///
  /// In en, this message translates to:
  /// **'{count} comments'**
  String countComments(Object count);

  /// No description provided for @durationHours.
  ///
  /// In en, this message translates to:
  /// **'{count} hr'**
  String durationHours(Object count);

  /// No description provided for @durationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count} min'**
  String durationMinutes(Object count);

  /// No description provided for @albumTracksDuration.
  ///
  /// In en, this message translates to:
  /// **'{tracks} tracks · {minutes} min'**
  String albumTracksDuration(Object tracks, Object minutes);

  /// No description provided for @albumNotFound.
  ///
  /// In en, this message translates to:
  /// **'Album not found'**
  String get albumNotFound;

  /// No description provided for @albumKindAlbum.
  ///
  /// In en, this message translates to:
  /// **'Album'**
  String get albumKindAlbum;

  /// No description provided for @albumKindSingle.
  ///
  /// In en, this message translates to:
  /// **'Single'**
  String get albumKindSingle;

  /// No description provided for @albumKindCompilation.
  ///
  /// In en, this message translates to:
  /// **'Compilation'**
  String get albumKindCompilation;

  /// No description provided for @albumTracksTitle.
  ///
  /// In en, this message translates to:
  /// **'Tracks'**
  String get albumTracksTitle;

  /// No description provided for @albumReleasedIn.
  ///
  /// In en, this message translates to:
  /// **'Released in {year}'**
  String albumReleasedIn(Object year);

  /// No description provided for @albumReleasedOn.
  ///
  /// In en, this message translates to:
  /// **'Released {date}'**
  String albumReleasedOn(Object date);

  /// No description provided for @artistFollowed.
  ///
  /// In en, this message translates to:
  /// **'Followed {name}'**
  String artistFollowed(Object name);

  /// No description provided for @artistUnfollowed.
  ///
  /// In en, this message translates to:
  /// **'Unfollowed'**
  String get artistUnfollowed;

  /// No description provided for @artistFollowFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not follow, try again later'**
  String get artistFollowFailed;

  /// No description provided for @artistUnfollowFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not unfollow, try again later'**
  String get artistUnfollowFailed;

  /// No description provided for @artistSimilar.
  ///
  /// In en, this message translates to:
  /// **'Similar Artists'**
  String get artistSimilar;

  /// No description provided for @artistHotTracksOf.
  ///
  /// In en, this message translates to:
  /// **'Top Tracks by {name}'**
  String artistHotTracksOf(Object name);

  /// No description provided for @artistLatestRelease.
  ///
  /// In en, this message translates to:
  /// **'Latest Release'**
  String get artistLatestRelease;

  /// No description provided for @artistHotTracks.
  ///
  /// In en, this message translates to:
  /// **'Top Tracks'**
  String get artistHotTracks;

  /// No description provided for @artistSinglesAndEps.
  ///
  /// In en, this message translates to:
  /// **'Singles & EPs'**
  String get artistSinglesAndEps;

  /// No description provided for @playlistSearchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search in playlist'**
  String get playlistSearchPlaceholder;

  /// No description provided for @playlistColTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get playlistColTitle;

  /// No description provided for @playlistColAlbum.
  ///
  /// In en, this message translates to:
  /// **'Album'**
  String get playlistColAlbum;

  /// No description provided for @playlistColAdded.
  ///
  /// In en, this message translates to:
  /// **'Date Added'**
  String get playlistColAdded;

  /// No description provided for @playlistEmpty.
  ///
  /// In en, this message translates to:
  /// **'No tracks in this playlist'**
  String get playlistEmpty;

  /// No description provided for @playlistNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No matches for \"{query}\"'**
  String playlistNoMatch(Object query);

  /// No description provided for @playlistTagCount.
  ///
  /// In en, this message translates to:
  /// **'\"{tag}\" has {count} tracks'**
  String playlistTagCount(Object tag, Object count);

  /// No description provided for @searchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search songs, albums, artists, and playlists'**
  String get searchPlaceholder;

  /// No description provided for @searchUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This plugin does not support search.'**
  String get searchUnsupported;

  /// No description provided for @searchRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent Searches'**
  String get searchRecent;

  /// No description provided for @searchRecentResults.
  ///
  /// In en, this message translates to:
  /// **'Recent Results'**
  String get searchRecentResults;

  /// No description provided for @searchHot.
  ///
  /// In en, this message translates to:
  /// **'Trending'**
  String get searchHot;

  /// No description provided for @searchRemoveHistory.
  ///
  /// In en, this message translates to:
  /// **'Remove from history'**
  String get searchRemoveHistory;

  /// No description provided for @searchNoSongs.
  ///
  /// In en, this message translates to:
  /// **'No songs found'**
  String get searchNoSongs;

  /// No description provided for @searchNoAlbums.
  ///
  /// In en, this message translates to:
  /// **'No albums found'**
  String get searchNoAlbums;

  /// No description provided for @searchNoArtists.
  ///
  /// In en, this message translates to:
  /// **'No artists found'**
  String get searchNoArtists;

  /// No description provided for @searchNoPlaylists.
  ///
  /// In en, this message translates to:
  /// **'No playlists found'**
  String get searchNoPlaylists;

  /// No description provided for @searchNoResults.
  ///
  /// In en, this message translates to:
  /// **'No results for \"{query}\"'**
  String searchNoResults(Object query);

  /// No description provided for @searchViewAllSongs.
  ///
  /// In en, this message translates to:
  /// **'View all {count} songs'**
  String searchViewAllSongs(Object count);

  /// No description provided for @searchViewAllAlbums.
  ///
  /// In en, this message translates to:
  /// **'View all {count} albums'**
  String searchViewAllAlbums(Object count);

  /// No description provided for @searchAllCount.
  ///
  /// In en, this message translates to:
  /// **'All {count}'**
  String searchAllCount(Object count);

  /// No description provided for @searchQueueName.
  ///
  /// In en, this message translates to:
  /// **'Search \"{query}\"'**
  String searchQueueName(Object query);

  /// No description provided for @searchMcpQueueName.
  ///
  /// In en, this message translates to:
  /// **'Search: {query}'**
  String searchMcpQueueName(Object query);

  /// No description provided for @commentSortHot.
  ///
  /// In en, this message translates to:
  /// **'Top'**
  String get commentSortHot;

  /// No description provided for @commentSortLatest.
  ///
  /// In en, this message translates to:
  /// **'Latest'**
  String get commentSortLatest;

  /// No description provided for @commentWrite.
  ///
  /// In en, this message translates to:
  /// **'Write Comment'**
  String get commentWrite;

  /// No description provided for @commentEmpty.
  ///
  /// In en, this message translates to:
  /// **'No comments yet'**
  String get commentEmpty;

  /// No description provided for @commentLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load comments'**
  String get commentLoadFailed;

  /// No description provided for @commentLikeFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to like'**
  String get commentLikeFailed;

  /// No description provided for @commentAnonymous.
  ///
  /// In en, this message translates to:
  /// **'Anonymous'**
  String get commentAnonymous;

  /// No description provided for @commentReply.
  ///
  /// In en, this message translates to:
  /// **'Reply'**
  String get commentReply;

  /// No description provided for @commentPosted.
  ///
  /// In en, this message translates to:
  /// **'Comment posted'**
  String get commentPosted;

  /// No description provided for @commentReplyPosted.
  ///
  /// In en, this message translates to:
  /// **'Reply posted'**
  String get commentReplyPosted;

  /// No description provided for @commentPostFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to post'**
  String get commentPostFailed;

  /// No description provided for @commentWriteTo.
  ///
  /// In en, this message translates to:
  /// **'Comment on'**
  String get commentWriteTo;

  /// No description provided for @commentPosting.
  ///
  /// In en, this message translates to:
  /// **'Posting…'**
  String get commentPosting;

  /// No description provided for @commentPost.
  ///
  /// In en, this message translates to:
  /// **'Post'**
  String get commentPost;

  /// No description provided for @commentPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Write a comment…'**
  String get commentPlaceholder;

  /// No description provided for @commentReplyPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Reply to {name}…'**
  String commentReplyPlaceholder(Object name);

  /// No description provided for @profileLocalUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Local Music does not have a profile page.'**
  String get profileLocalUnsupported;

  /// No description provided for @profileSourceUnsupported.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" does not have a profile page.'**
  String profileSourceUnsupported(Object name);

  /// No description provided for @profileSignInHint.
  ///
  /// In en, this message translates to:
  /// **'Sign in to \"{name}\" to view your profile.'**
  String profileSignInHint(Object name);

  /// No description provided for @profileTopArtists.
  ///
  /// In en, this message translates to:
  /// **'Top Artists'**
  String get profileTopArtists;

  /// No description provided for @profileMostPlayed.
  ///
  /// In en, this message translates to:
  /// **'Most Played'**
  String get profileMostPlayed;

  /// No description provided for @profileMyPlaylists.
  ///
  /// In en, this message translates to:
  /// **'My Playlists'**
  String get profileMyPlaylists;

  /// No description provided for @signOutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out of \"{name}\"?'**
  String signOutConfirmTitle(Object name);

  /// No description provided for @signOutConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Your library, playlists, and recommendations from this source will be hidden\nuntil you sign in again.'**
  String get signOutConfirmMessage;

  /// No description provided for @signInDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to {name}'**
  String signInDialogTitle(Object name);

  /// No description provided for @signInQrFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to generate QR code'**
  String get signInQrFailed;

  /// No description provided for @remoteNeedSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in required'**
  String get remoteNeedSignIn;

  /// No description provided for @remoteErrorKind.
  ///
  /// In en, this message translates to:
  /// **'Error ({kind})'**
  String remoteErrorKind(Object kind);

  /// No description provided for @remotePluginMissing.
  ///
  /// In en, this message translates to:
  /// **'Plugin {id} is not loaded. You can reload plugins in Settings.'**
  String remotePluginMissing(Object id);

  /// No description provided for @remoteSwitchToLocalHint.
  ///
  /// In en, this message translates to:
  /// **'You can switch back to Local Music in Settings'**
  String get remoteSwitchToLocalHint;

  /// No description provided for @remoteNoDiscover.
  ///
  /// In en, this message translates to:
  /// **'This plugin has no Explore page. Try Search instead.'**
  String get remoteNoDiscover;

  /// No description provided for @remoteNoHome.
  ///
  /// In en, this message translates to:
  /// **'This plugin has no Home page. Try Search instead.'**
  String get remoteNoHome;

  /// No description provided for @remoteNoContent.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet.'**
  String get remoteNoContent;

  /// No description provided for @remotePlayAlbumFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not play this album, try again later'**
  String get remotePlayAlbumFailed;

  /// No description provided for @greetingLateNight.
  ///
  /// In en, this message translates to:
  /// **'Late night'**
  String get greetingLateNight;

  /// No description provided for @greetingMorning.
  ///
  /// In en, this message translates to:
  /// **'Good morning'**
  String get greetingMorning;

  /// No description provided for @greetingNoon.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon'**
  String get greetingNoon;

  /// No description provided for @greetingAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon'**
  String get greetingAfternoon;

  /// No description provided for @greetingEvening.
  ///
  /// In en, this message translates to:
  /// **'Good evening'**
  String get greetingEvening;

  /// No description provided for @localRecentlyAdded.
  ///
  /// In en, this message translates to:
  /// **'Recently Added'**
  String get localRecentlyAdded;

  /// No description provided for @localEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'No songs yet. Add a music folder in Settings'**
  String get localEmptyHint;

  /// No description provided for @localArtistNotFound.
  ///
  /// In en, this message translates to:
  /// **'Artist not found'**
  String get localArtistNotFound;

  /// No description provided for @localFileMovedOrDeleted.
  ///
  /// In en, this message translates to:
  /// **'File was moved or deleted'**
  String get localFileMovedOrDeleted;

  /// No description provided for @timeJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get timeJustNow;

  /// No description provided for @timeMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} min ago'**
  String timeMinutesAgo(Object count);

  /// No description provided for @timeHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} hr ago'**
  String timeHoursAgo(Object count);

  /// No description provided for @timeDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count}d ago'**
  String timeDaysAgo(Object count);

  /// No description provided for @timeMonthsAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} mo ago'**
  String timeMonthsAgo(Object count);

  /// No description provided for @timeYearsAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} yr ago'**
  String timeYearsAgo(Object count);

  /// No description provided for @timeToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get timeToday;

  /// No description provided for @timeYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get timeYesterday;

  /// No description provided for @dateYear.
  ///
  /// In en, this message translates to:
  /// **'{year}'**
  String dateYear(Object year);

  /// No description provided for @dateYearMonth.
  ///
  /// In en, this message translates to:
  /// **'{year}-{month}'**
  String dateYearMonth(Object year, Object month);

  /// No description provided for @dateMonthDay.
  ///
  /// In en, this message translates to:
  /// **'{month}/{day}'**
  String dateMonthDay(Object month, Object day);

  /// No description provided for @dateYearMonthDay.
  ///
  /// In en, this message translates to:
  /// **'{year}-{month}-{day}'**
  String dateYearMonthDay(Object year, Object month, Object day);

  /// No description provided for @toastSignedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in: {name}'**
  String toastSignedInAs(Object name);

  /// No description provided for @toastPipBlocked.
  ///
  /// In en, this message translates to:
  /// **'Could not open the mini window — allow pop-ups for this site and try again'**
  String get toastPipBlocked;

  /// No description provided for @toastNotSignedIn.
  ///
  /// In en, this message translates to:
  /// **'Not signed in'**
  String get toastNotSignedIn;

  /// No description provided for @toastSignOutFailed.
  ///
  /// In en, this message translates to:
  /// **'Sign out failed'**
  String get toastSignOutFailed;

  /// No description provided for @toastPlayAlbumFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not play this album'**
  String get toastPlayAlbumFailed;

  /// No description provided for @toastPlayPlaylistFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not play this playlist'**
  String get toastPlayPlaylistFailed;

  /// No description provided for @toastPlaybackError.
  ///
  /// In en, this message translates to:
  /// **'Playback error: {error}'**
  String toastPlaybackError(Object error);

  /// No description provided for @toastCannotPlayTrack.
  ///
  /// In en, this message translates to:
  /// **'Cannot play \"{title}\"'**
  String toastCannotPlayTrack(Object title);

  /// No description provided for @toastStationEmpty.
  ///
  /// In en, this message translates to:
  /// **'No tracks in {name}'**
  String toastStationEmpty(Object name);

  /// No description provided for @toastStationOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open {name}'**
  String toastStationOpenFailed(Object name);

  /// No description provided for @toastAddedToPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Added to \"{name}\"'**
  String toastAddedToPlaylist(Object name);

  /// No description provided for @toastAddToPlaylistFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not add to \"{name}\"'**
  String toastAddToPlaylistFailed(Object name);

  /// No description provided for @toastPlaylistCreated.
  ///
  /// In en, this message translates to:
  /// **'Created playlist \"{name}\"'**
  String toastPlaylistCreated(Object name);

  /// No description provided for @toastCreatePlaylistFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create playlist'**
  String get toastCreatePlaylistFailed;

  /// No description provided for @toastRemovedFromPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Removed from playlist'**
  String get toastRemovedFromPlaylist;

  /// No description provided for @toastRemoveFromPlaylistFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not remove from playlist'**
  String get toastRemoveFromPlaylistFailed;

  /// No description provided for @toastNoSimilarFound.
  ///
  /// In en, this message translates to:
  /// **'No similar tracks found'**
  String get toastNoSimilarFound;

  /// No description provided for @toastSimilarQueueName.
  ///
  /// In en, this message translates to:
  /// **'Similar to \"{title}\"'**
  String toastSimilarQueueName(Object title);

  /// No description provided for @toastFindSimilarFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not find similar tracks'**
  String get toastFindSimilarFailed;

  /// No description provided for @toastActionFailed.
  ///
  /// In en, this message translates to:
  /// **'\"{title}\" failed'**
  String toastActionFailed(Object title);

  /// No description provided for @toastDisliked.
  ///
  /// In en, this message translates to:
  /// **'We\'ll recommend fewer tracks like this'**
  String get toastDisliked;

  /// No description provided for @toastDislikeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not notify {name}'**
  String toastDislikeFailed(Object name);

  /// No description provided for @toastLikeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not like this track'**
  String get toastLikeFailed;

  /// No description provided for @toastUnlikeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not unlike this track'**
  String get toastUnlikeFailed;

  /// No description provided for @toastSaveAlbumFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save this album'**
  String get toastSaveAlbumFailed;

  /// No description provided for @toastUnsaveAlbumFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not remove this album'**
  String get toastUnsaveAlbumFailed;

  /// No description provided for @toastAlbumSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved \"{title}\"'**
  String toastAlbumSaved(Object title);

  /// No description provided for @toastAlbumUnsaved.
  ///
  /// In en, this message translates to:
  /// **'Removed from library'**
  String get toastAlbumUnsaved;

  /// No description provided for @toastCoverFetched.
  ///
  /// In en, this message translates to:
  /// **'Cover updated'**
  String get toastCoverFetched;

  /// No description provided for @toastCoverNotFound.
  ///
  /// In en, this message translates to:
  /// **'No matching cover found'**
  String get toastCoverNotFound;

  /// No description provided for @toastCoverPickNeeded.
  ///
  /// In en, this message translates to:
  /// **'Please select image on server filesystem, then call API to set'**
  String get toastCoverPickNeeded;

  /// No description provided for @toastSavePlaylistFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save this playlist'**
  String get toastSavePlaylistFailed;

  /// No description provided for @toastUnsavePlaylistFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not remove this playlist'**
  String get toastUnsavePlaylistFailed;

  /// No description provided for @toastPlaylistSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved \"{title}\"'**
  String toastPlaylistSaved(Object title);

  /// No description provided for @toastPlaylistUnsaved.
  ///
  /// In en, this message translates to:
  /// **'Removed from library'**
  String get toastPlaylistUnsaved;

  /// No description provided for @pluginErrIdTaken.
  ///
  /// In en, this message translates to:
  /// **'id {id} is already in use'**
  String pluginErrIdTaken(Object id);

  /// No description provided for @pluginErrMinAppVersion.
  ///
  /// In en, this message translates to:
  /// **'Requires YesPlayMusic {required} or later (current: {current})'**
  String pluginErrMinAppVersion(Object required, Object current);

  /// No description provided for @pluginErrEmptyLink.
  ///
  /// In en, this message translates to:
  /// **'Please enter a link'**
  String get pluginErrEmptyLink;

  /// No description provided for @pluginErrInvalidLink.
  ///
  /// In en, this message translates to:
  /// **'Unrecognized link'**
  String get pluginErrInvalidLink;

  /// No description provided for @pluginErrDownloadNetwork.
  ///
  /// In en, this message translates to:
  /// **'Download failed, check your network: {error}'**
  String pluginErrDownloadNetwork(Object error);

  /// No description provided for @pluginErrRepoNotFound.
  ///
  /// In en, this message translates to:
  /// **'GitHub repository {slug} not found'**
  String pluginErrRepoNotFound(Object slug);

  /// No description provided for @pluginErrNoManifestInPath.
  ///
  /// In en, this message translates to:
  /// **'No plugin.json found in {path}'**
  String pluginErrNoManifestInPath(Object path);

  /// No description provided for @pluginErrNoManifestInLink.
  ///
  /// In en, this message translates to:
  /// **'No plugin.json found at this link'**
  String get pluginErrNoManifestInLink;

  /// No description provided for @pluginErrMissingEntry.
  ///
  /// In en, this message translates to:
  /// **'Plugin is missing entry file {file}'**
  String pluginErrMissingEntry(Object file);

  /// No description provided for @pluginErrNotFoundUrl.
  ///
  /// In en, this message translates to:
  /// **'Not found: {url}'**
  String pluginErrNotFoundUrl(Object url);

  /// No description provided for @pluginErrGithubRateLimit.
  ///
  /// In en, this message translates to:
  /// **'GitHub temporarily declined the request (rate limit). Please try again later'**
  String get pluginErrGithubRateLimit;

  /// No description provided for @pluginErrDownloadHttp.
  ///
  /// In en, this message translates to:
  /// **'Download failed: HTTP {code}'**
  String pluginErrDownloadHttp(Object code);

  /// No description provided for @pluginErrNonPublicUrl.
  ///
  /// In en, this message translates to:
  /// **'Link must not point to localhost, private networks or reserved addresses'**
  String get pluginErrNonPublicUrl;

  /// No description provided for @pluginErrTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Plugin is too large (exceeds 50 MB)'**
  String get pluginErrTooLarge;

  /// No description provided for @pluginErrInvalidZip.
  ///
  /// In en, this message translates to:
  /// **'Downloaded file is not a valid .zip archive'**
  String get pluginErrInvalidZip;

  /// No description provided for @pluginErrManifestJson.
  ///
  /// In en, this message translates to:
  /// **'plugin.json is not valid JSON: {error}'**
  String pluginErrManifestJson(Object error);

  /// No description provided for @pluginErrManifestObject.
  ///
  /// In en, this message translates to:
  /// **'plugin.json must be a JSON object'**
  String get pluginErrManifestObject;

  /// No description provided for @pluginErrManifestIdChars.
  ///
  /// In en, this message translates to:
  /// **'id \"{id}\" may only contain lowercase letters, digits, and . _ -'**
  String pluginErrManifestIdChars(Object id);

  /// No description provided for @pluginErrManifestIdLocal.
  ///
  /// In en, this message translates to:
  /// **'id \"local\" is reserved'**
  String get pluginErrManifestIdLocal;

  /// No description provided for @pluginErrManifestNoName.
  ///
  /// In en, this message translates to:
  /// **'Missing name'**
  String get pluginErrManifestNoName;

  /// No description provided for @pluginErrManifestMain.
  ///
  /// In en, this message translates to:
  /// **'main \"{file}\" must be a .js file inside the plugin folder'**
  String pluginErrManifestMain(Object file);

  /// No description provided for @pluginErrManifestIcon.
  ///
  /// In en, this message translates to:
  /// **'icon \"{file}\" must be a png, jpg, or webp file inside the plugin folder'**
  String pluginErrManifestIcon(Object file);

  /// No description provided for @pluginErrStopped.
  ///
  /// In en, this message translates to:
  /// **'{name} has stopped'**
  String pluginErrStopped(Object name);

  /// No description provided for @pluginErrNoManifestDir.
  ///
  /// In en, this message translates to:
  /// **'{dir}: missing plugin.json'**
  String pluginErrNoManifestDir(Object dir);

  /// No description provided for @pluginErrMinVersionSimple.
  ///
  /// In en, this message translates to:
  /// **'{name} requires YesPlayMusic {version} or later'**
  String pluginErrMinVersionSimple(Object name, Object version);

  /// No description provided for @pluginErrProcessExited.
  ///
  /// In en, this message translates to:
  /// **'{name}: plugin process exited unexpectedly'**
  String pluginErrProcessExited(Object name);

  /// No description provided for @pluginErrNotObject.
  ///
  /// In en, this message translates to:
  /// **'{name}.{op} did not return an object'**
  String pluginErrNotObject(Object name, Object op);

  /// No description provided for @pluginErrNotArray.
  ///
  /// In en, this message translates to:
  /// **'{name}.{op} did not return an array'**
  String pluginErrNotArray(Object name, Object op);

  /// No description provided for @pluginErrInvalidStreamUrl.
  ///
  /// In en, this message translates to:
  /// **'{name} returned an invalid stream URL'**
  String pluginErrInvalidStreamUrl(Object name);

  /// No description provided for @pluginErrDuplicateId.
  ///
  /// In en, this message translates to:
  /// **'Duplicate plugin id: {id}'**
  String pluginErrDuplicateId(Object id);

  /// No description provided for @pluginErrTimeoutDisabled.
  ///
  /// In en, this message translates to:
  /// **'Plugin did not respond within {seconds}s and was disabled'**
  String pluginErrTimeoutDisabled(Object seconds);

  /// No description provided for @pluginErrOomDisabled.
  ///
  /// In en, this message translates to:
  /// **'Plugin ran out of memory and was disabled'**
  String get pluginErrOomDisabled;

  /// No description provided for @pluginErrLoadTimeout.
  ///
  /// In en, this message translates to:
  /// **'Load timed out'**
  String get pluginErrLoadTimeout;

  /// No description provided for @pluginErrOpTimeout.
  ///
  /// In en, this message translates to:
  /// **'{op} timed out ({seconds}s)'**
  String pluginErrOpTimeout(Object op, Object seconds);

  /// No description provided for @pluginErrClosed.
  ///
  /// In en, this message translates to:
  /// **'Plugin is closed'**
  String get pluginErrClosed;

  /// No description provided for @sourceErrUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{name} does not support {op}'**
  String sourceErrUnsupported(Object name, Object op);

  /// No description provided for @sourceErrNotFound.
  ///
  /// In en, this message translates to:
  /// **'Source not found: {source}'**
  String sourceErrNotFound(Object source);

  /// No description provided for @actionReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get actionReplace;

  /// No description provided for @pluginIdConflict.
  ///
  /// In en, this message translates to:
  /// **'“{name}” is already installed from {source}, a different source with the same id. Replacing it clears its settings, sign-in and granted permissions.'**
  String pluginIdConflict(Object name, Object source);

  /// No description provided for @pluginIdConflictUnknown.
  ///
  /// In en, this message translates to:
  /// **'“{name}” is already installed with the same id, but it can’t be confirmed to come from the same source. Replacing it clears its settings, sign-in and granted permissions.'**
  String pluginIdConflictUnknown(Object name);

  /// No description provided for @pluginCheckUpdate.
  ///
  /// In en, this message translates to:
  /// **'Check for Updates'**
  String get pluginCheckUpdate;

  /// No description provided for @pluginUpToDate.
  ///
  /// In en, this message translates to:
  /// **'“{name}” is up to date'**
  String pluginUpToDate(Object name);

  /// No description provided for @pluginUpdateFoundToast.
  ///
  /// In en, this message translates to:
  /// **'“{name}” can be updated to {version}'**
  String pluginUpdateFoundToast(Object name, Object version);

  /// No description provided for @pluginUpdateCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t check for updates: {error}'**
  String pluginUpdateCheckFailed(Object error);

  /// No description provided for @pluginSectionUpdates.
  ///
  /// In en, this message translates to:
  /// **'Updates'**
  String get pluginSectionUpdates;

  /// No description provided for @pluginAutoUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update Automatically'**
  String get pluginAutoUpdate;

  /// No description provided for @pluginAutoUpdateDetail.
  ///
  /// In en, this message translates to:
  /// **'Installs new versions in the background. Versions that ask for new permissions still need your confirmation.'**
  String get pluginAutoUpdateDetail;

  /// No description provided for @pluginAutoUpdateUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Only available for plugins installed from GitHub or with a GitHub repository in plugin.json.'**
  String get pluginAutoUpdateUnsupported;

  /// No description provided for @pluginAutoUpdatedToast.
  ///
  /// In en, this message translates to:
  /// **'Updated “{name}” to {version}'**
  String pluginAutoUpdatedToast(Object name, Object version);

  /// No description provided for @settingsReplayGain.
  ///
  /// In en, this message translates to:
  /// **'Volume Normalization'**
  String get settingsReplayGain;

  /// No description provided for @settingsReplayGainHint.
  ///
  /// In en, this message translates to:
  /// **'Play every track at the same loudness'**
  String get settingsReplayGainHint;

  /// No description provided for @gainModeOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get gainModeOff;

  /// No description provided for @gainModeTrack.
  ///
  /// In en, this message translates to:
  /// **'Per Track'**
  String get gainModeTrack;

  /// No description provided for @gainModeAlbum.
  ///
  /// In en, this message translates to:
  /// **'Per Album'**
  String get gainModeAlbum;

  /// No description provided for @gainModeSmart.
  ///
  /// In en, this message translates to:
  /// **'Smart'**
  String get gainModeSmart;

  /// No description provided for @gainModeOffInfo.
  ///
  /// In en, this message translates to:
  /// **'Tracks play at their original volume.'**
  String get gainModeOffInfo;

  /// No description provided for @gainModeTrackInfo.
  ///
  /// In en, this message translates to:
  /// **'Each track is adjusted to a similar loudness. Best for shuffle, or playlists with songs from different albums.'**
  String get gainModeTrackInfo;

  /// No description provided for @gainModeAlbumInfo.
  ///
  /// In en, this message translates to:
  /// **'The whole album is adjusted together, so the loud and quiet parts between its songs stay as intended. Best for listening to full albums.'**
  String get gainModeAlbumInfo;

  /// No description provided for @gainModeSmartInfo.
  ///
  /// In en, this message translates to:
  /// **'Uses Per Album when you play an album in order, and Per Track otherwise (shuffle, playlists, radio).'**
  String get gainModeSmartInfo;

  /// No description provided for @gainModeNote.
  ///
  /// In en, this message translates to:
  /// **'Needs ReplayGain tags in the file, or loudness info from the plugin. Tracks without either are not adjusted.'**
  String get gainModeNote;

  /// No description provided for @settingsEqualizer.
  ///
  /// In en, this message translates to:
  /// **'Equalizer'**
  String get settingsEqualizer;

  /// No description provided for @eqPresetFlat.
  ///
  /// In en, this message translates to:
  /// **'Flat'**
  String get eqPresetFlat;

  /// No description provided for @eqPresetPop.
  ///
  /// In en, this message translates to:
  /// **'Pop'**
  String get eqPresetPop;

  /// No description provided for @eqPresetRock.
  ///
  /// In en, this message translates to:
  /// **'Rock'**
  String get eqPresetRock;

  /// No description provided for @eqPresetVocal.
  ///
  /// In en, this message translates to:
  /// **'Vocal'**
  String get eqPresetVocal;

  /// No description provided for @eqPresetBassBoost.
  ///
  /// In en, this message translates to:
  /// **'Bass Boost'**
  String get eqPresetBassBoost;

  /// No description provided for @eqPresetTrebleBoost.
  ///
  /// In en, this message translates to:
  /// **'Treble Boost'**
  String get eqPresetTrebleBoost;

  /// No description provided for @eqPresetClassical.
  ///
  /// In en, this message translates to:
  /// **'Classical'**
  String get eqPresetClassical;

  /// No description provided for @eqPresetJazz.
  ///
  /// In en, this message translates to:
  /// **'Jazz'**
  String get eqPresetJazz;

  /// No description provided for @eqPresetElectronic.
  ///
  /// In en, this message translates to:
  /// **'Electronic'**
  String get eqPresetElectronic;

  /// No description provided for @eqPresetCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get eqPresetCustom;

  /// No description provided for @sleepTimer.
  ///
  /// In en, this message translates to:
  /// **'Sleep Timer'**
  String get sleepTimer;

  /// No description provided for @sleepMinutes.
  ///
  /// In en, this message translates to:
  /// **'{n} min'**
  String sleepMinutes(Object n);

  /// No description provided for @sleepCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom…'**
  String get sleepCustom;

  /// No description provided for @sleepAfterTrack.
  ///
  /// In en, this message translates to:
  /// **'End of This Track'**
  String get sleepAfterTrack;

  /// No description provided for @sleepOff.
  ///
  /// In en, this message translates to:
  /// **'Turn Off Timer'**
  String get sleepOff;

  /// No description provided for @sleepLeft.
  ///
  /// In en, this message translates to:
  /// **'{time} left'**
  String sleepLeft(Object time);

  /// No description provided for @sleepCustomTitle.
  ///
  /// In en, this message translates to:
  /// **'Stop Playback After'**
  String get sleepCustomTitle;

  /// No description provided for @sleepCustomPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Minutes'**
  String get sleepCustomPlaceholder;

  /// No description provided for @sleepCustomAction.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get sleepCustomAction;

  /// No description provided for @toastSleepIn.
  ///
  /// In en, this message translates to:
  /// **'Playback will stop in {n} min'**
  String toastSleepIn(Object n);

  /// No description provided for @toastSleepAfterTrack.
  ///
  /// In en, this message translates to:
  /// **'Playback will stop after this track'**
  String get toastSleepAfterTrack;

  /// No description provided for @toastSleepOff.
  ///
  /// In en, this message translates to:
  /// **'Sleep timer off'**
  String get toastSleepOff;

  /// No description provided for @shortcutEnableGlobal.
  ///
  /// In en, this message translates to:
  /// **'Enable global shortcuts'**
  String get shortcutEnableGlobal;

  /// No description provided for @shortcutResetDefaults.
  ///
  /// In en, this message translates to:
  /// **'Reset Defaults'**
  String get shortcutResetDefaults;

  /// No description provided for @shortcutColumnAction.
  ///
  /// In en, this message translates to:
  /// **'Action'**
  String get shortcutColumnAction;

  /// No description provided for @shortcutScopeApp.
  ///
  /// In en, this message translates to:
  /// **'In-App'**
  String get shortcutScopeApp;

  /// No description provided for @shortcutScopeGlobal.
  ///
  /// In en, this message translates to:
  /// **'Global'**
  String get shortcutScopeGlobal;

  /// No description provided for @shortcutUnset.
  ///
  /// In en, this message translates to:
  /// **'Unset'**
  String get shortcutUnset;

  /// No description provided for @shortcutOpenSearch.
  ///
  /// In en, this message translates to:
  /// **'Open Search'**
  String get shortcutOpenSearch;

  /// No description provided for @shortcutModifiers.
  ///
  /// In en, this message translates to:
  /// **'Modifiers'**
  String get shortcutModifiers;

  /// No description provided for @shortcutMainKey.
  ///
  /// In en, this message translates to:
  /// **'Key'**
  String get shortcutMainKey;

  /// No description provided for @shortcutMoreKeys.
  ///
  /// In en, this message translates to:
  /// **'More Keys'**
  String get shortcutMoreKeys;

  /// No description provided for @shortcutCommonKeys.
  ///
  /// In en, this message translates to:
  /// **'Common Keys'**
  String get shortcutCommonKeys;

  /// No description provided for @shortcutClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get shortcutClear;

  /// No description provided for @shortcutReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get shortcutReplace;

  /// No description provided for @shortcutConflictUsedBy.
  ///
  /// In en, this message translates to:
  /// **'Used by “{action}”'**
  String shortcutConflictUsedBy(Object action);

  /// No description provided for @storageCover.
  ///
  /// In en, this message translates to:
  /// **'Artwork {size}'**
  String storageCover(Object size);

  /// No description provided for @pluginAccountAdminOnly.
  ///
  /// In en, this message translates to:
  /// **'Plugin accounts are managed by the NAS administrator.'**
  String get pluginAccountAdminOnly;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['de', 'en', 'es', 'fr', 'id', 'it', 'ja', 'ko', 'nl', 'pl', 'pt', 'ru', 'th', 'tr', 'vi', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {

  // Lookup logic when language+script codes are specified.
  switch (locale.languageCode) {
    case 'zh': {
  switch (locale.scriptCode) {
    case 'Hant': return AppLocalizationsZhHant();
   }
  break;
   }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de': return AppLocalizationsDe();
    case 'en': return AppLocalizationsEn();
    case 'es': return AppLocalizationsEs();
    case 'fr': return AppLocalizationsFr();
    case 'id': return AppLocalizationsId();
    case 'it': return AppLocalizationsIt();
    case 'ja': return AppLocalizationsJa();
    case 'ko': return AppLocalizationsKo();
    case 'nl': return AppLocalizationsNl();
    case 'pl': return AppLocalizationsPl();
    case 'pt': return AppLocalizationsPt();
    case 'ru': return AppLocalizationsRu();
    case 'th': return AppLocalizationsTh();
    case 'tr': return AppLocalizationsTr();
    case 'vi': return AppLocalizationsVi();
    case 'zh': return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.'
  );
}
