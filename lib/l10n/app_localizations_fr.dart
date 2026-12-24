// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get settingsGeneralTitle => 'Paramètres généraux';

  @override
  String get settingsGeneralDescription =>
      'Préférences et configuration de l\'application.';

  @override
  String get settingsAppearanceTitle => 'Paramètres d\'apparence';

  @override
  String get settingsAppearanceSubtitle => 'Personnaliser l\'apparence';

  @override
  String get appearanceScreenTitle => 'Apparence';

  @override
  String get appearanceDescription =>
      'Personnalisez l\'apparence de l\'application.';

  @override
  String get appearanceThemeMode => 'Thème';

  @override
  String get themeLight => 'Clair';

  @override
  String get themeDark => 'Sombre';

  @override
  String get themeSystem => 'Système';

  @override
  String get appearanceAccentColor => 'Couleur d\'accent';

  @override
  String get appearanceLanguage => 'Langue';

  @override
  String get appearanceLanguageSystem => 'Suivre l\'appareil';

  @override
  String get appearanceLanguageEnglish => 'English';

  @override
  String get appearanceLanguageFrench => 'Français';

  @override
  String get commonBackToSettings => 'Retour aux paramètres';

  @override
  String get commonCancel => 'Annuler';

  @override
  String get commonRetry => 'Réessayer';

  @override
  String get desktopSettingsTitle => 'Paramètres du bureau';

  @override
  String get desktopHeading => 'Bureau';

  @override
  String get desktopDescription =>
      'Paramètres propres à l\'ordinateur et opérations sur les fichiers.';

  @override
  String get desktopFileOperations => 'Opérations sur les fichiers';

  @override
  String get desktopFileOperationsSubtitle =>
      'Gérer les opérations sur les fichiers et les autorisations';

  @override
  String get desktopGuiAutomation => 'Automatisation de l\'interface';

  @override
  String get desktopGuiAutomationSubtitle =>
      'Plugin de l\'environnement. Désactivé s\'il ne le fournit pas.';

  @override
  String get llmProviderSettingsTitle => 'Fournisseurs de modèles';

  @override
  String get llmProviderHermesDescription =>
      'Cette application utilise Hermes Agent comme environnement d\'exécution principal. La discussion et les fonctions associées passent par votre installation locale de Hermes.';

  @override
  String get llmProviderOpenConfig => 'Ouvrir la configuration';

  @override
  String get llmProviderSystemStatus => 'État du système';

  @override
  String get llmProviderPrimaryRuntime => 'Environnement d\'agent principal';

  @override
  String get llmProviderSupportProviders =>
      'Fournisseurs de modèles d\'appoint';

  @override
  String get llmProviderSupportProvidersSubtitle =>
      'Outils facultatifs comme Ollama ou LM Studio';

  @override
  String get visionSettingsTitle => 'Paramètres de vision';

  @override
  String get visionServiceStatus => 'État des services';

  @override
  String get visionMainService => 'Service de vision principal';

  @override
  String get visionRegionCaptureService => 'Service de capture de zone';

  @override
  String get visionCameraCaptureService => 'Service de capture caméra';

  @override
  String get visionOcrService => 'Service de reconnaissance de texte (OCR)';

  @override
  String get visionInitialized => 'Initialisé';

  @override
  String get visionNotInitialized => 'Non initialisé';

  @override
  String get visionCameraPreview => 'Aperçu de la caméra';

  @override
  String get visionCameraPreviewNote =>
      'Aperçu local seulement (v4l2/ffmpeg). Les images ne sont ni enregistrées ni envoyées.';

  @override
  String get visionTestResults => 'Résultats des tests';

  @override
  String get visionInitializeAll => 'Initialiser tous les services';

  @override
  String get visionInitializing => 'Initialisation des services…';

  @override
  String get visionInitComplete => 'Initialisation terminée';

  @override
  String get visionInitIncomplete =>
      'Certains services n\'ont pas démarré. Voir les résultats ci-dessous.';

  @override
  String visionInitFailed(String error) {
    return 'Échec de l\'initialisation : $error';
  }

  @override
  String visionResultInitialized(String service) {
    return '✅ $service : initialisé';
  }

  @override
  String visionResultError(String service, String error) {
    return '❌ $service : $error';
  }

  @override
  String visionLinuxCameraStarted(String device) {
    return '✅ Capture de la caméra Linux démarrée ($device)';
  }

  @override
  String visionLinuxCameraError(String error) {
    return '❌ Caméra Linux : $error';
  }

  @override
  String visionFatalError(String error) {
    return '❌ Erreur fatale : $error';
  }

  @override
  String get meshTitle => 'Maillage d\'appareils';

  @override
  String get meshRevokeTitle => 'Révoquer l\'appareil?';

  @override
  String meshRevokeBody(String device) {
    return 'Révoquer $device? L\'appareil devra s\'inscrire de nouveau pour se reconnecter.';
  }

  @override
  String get meshRevoke => 'Révoquer';

  @override
  String get meshRevoked => 'Appareil révoqué';

  @override
  String get meshRevokeFailed => 'Impossible de révoquer l\'appareil';

  @override
  String get meshThisDevice => 'Cet appareil';

  @override
  String get meshRegisteredDevices => 'Appareils inscrits';

  @override
  String get meshLoadFailed => 'Impossible de charger les appareils';

  @override
  String get meshNoDevices => 'Aucun autre appareil inscrit.';

  @override
  String get meshStatusConnected => 'Connecté au connecteur infonuagique';

  @override
  String get meshStatusConnecting => 'Connexion…';

  @override
  String get meshStatusError => 'Erreur de connexion';

  @override
  String get meshStatusDisconnected => 'Déconnecté';

  @override
  String get meshUnknownPlatform => 'plateforme inconnue';

  @override
  String get meshNever => 'jamais';

  @override
  String get meshOnline => 'en ligne';

  @override
  String meshLastSeen(String time) {
    return 'dernière connexion : $time';
  }

  @override
  String get meshRuntimeAvailable => 'environnement d\'exécution disponible';

  @override
  String get commonConnected => 'Connecté';

  @override
  String get commonDisconnected => 'Déconnecté';

  @override
  String get connectionSettingsTitle => 'Paramètres de connexion';

  @override
  String get connectionHeading => 'Connexion';

  @override
  String get connectionDescription =>
      'Gérer les connexions du tunnel et du service d\'arrière-plan.';

  @override
  String get connectionDaemonSettings => 'Service d\'arrière-plan';

  @override
  String get connectionDaemonSubtitle =>
      'Configurer le service de la zone de notification';

  @override
  String get connectionDeviceMeshSubtitle =>
      'Appareils inscrits et présence infonuagique';

  @override
  String get connectionStatusTitle => 'État de la connexion';

  @override
  String get connectionStatusSubtitle => 'Voir l\'état actuel de la connexion';

  @override
  String get connectionRemoteHubTitle => 'Accès distant au concentrateur';

  @override
  String get connectionRemoteHubSubtitle =>
      'Désactivé par défaut. Une fois activé, le concentrateur écoute au-delà de cet ordinateur et chaque point privé exige un jeton. Prend effet après un redémarrage.';

  @override
  String get connectionRemoteHubRestart =>
      'Redémarrez l\'application pour appliquer cette modification.';

  @override
  String get connectionRemoteHubTokenLabel =>
      'Jeton du concentrateur (à saisir sur votre téléphone)';

  @override
  String get connectionRemoteHubTokenPending =>
      'Un jeton sera créé au redémarrage de l\'application.';

  @override
  String get connectionRemoteHubCopy => 'Copier le jeton';

  @override
  String get connectionRemoteHubCopied => 'Jeton du concentrateur copié.';

  @override
  String get connectionRerunWizard => 'Relancer l\'assistant de configuration';

  @override
  String get connectionRerunWizardSubtitle =>
      'Reconfigurer la connexion à la passerelle';

  @override
  String get connectionRerunWizardBody =>
      'Cela effacera votre configuration enregistrée et relancera l\'assistant de configuration. Vous devrez reconfigurer la connexion à votre passerelle.\n\nContinuer?';

  @override
  String get connectionClearAndRerun => 'Effacer et relancer';

  @override
  String connectionClearFailed(String error) {
    return 'Impossible d\'effacer les données de configuration : $error';
  }

  @override
  String get daemonSettingsTitle => 'Service de la zone de notification';

  @override
  String get daemonHeading => 'Configuration de la zone de notification';

  @override
  String get daemonDescription =>
      'Configurer le comportement et l\'apparence du service de la zone de notification';

  @override
  String get daemonNotAvailableYet =>
      'Pas encore disponible : les réglages de la zone de notification et de connexion ci-dessous ne sont ni enregistrés ni appliqués. Les valeurs affichées sont celles par défaut.';

  @override
  String get daemonRealtimeStatus => 'État de la connexion en temps réel';

  @override
  String get daemonConnectionType => 'Type de connexion';

  @override
  String get daemonVersion => 'Version';

  @override
  String get daemonAvailableModels => 'Modèles disponibles';

  @override
  String daemonModelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count modèles',
      one: '$count modèle',
    );
    return '$_temp0';
  }

  @override
  String get daemonError => 'Erreur';

  @override
  String daemonLastUpdated(String time) {
    return 'Dernière mise à jour : $time';
  }

  @override
  String get daemonLoadingStatus => 'Chargement de l\'état de la connexion…';

  @override
  String get daemonEnableTray => 'Activer la zone de notification';

  @override
  String get daemonStartMinimized => 'Démarrer réduit';

  @override
  String get daemonStartMinimizedSubtitle =>
      'Démarrer l\'application réduite dans la zone de notification';

  @override
  String get daemonEnableNotifications => 'Activer les notifications';

  @override
  String get daemonEnableNotificationsSubtitle =>
      'Afficher des notifications système pour les événements importants';

  @override
  String get daemonAutoStart => 'Démarrage automatique du service';

  @override
  String get daemonAutoStartSubtitle =>
      'Démarrer automatiquement le service avec l\'ordinateur';

  @override
  String get daemonTrayIconTheme => 'Style de l\'icône';

  @override
  String get daemonTrayIconThemeSubtitle =>
      'Choisir le style de l\'icône dans la zone de notification';

  @override
  String get themeMonochrome => 'Monochrome';

  @override
  String get daemonConnectionTimeout => 'Délai de connexion';

  @override
  String get daemonConnectionTimeoutSubtitle =>
      'Délai d\'attente des connexions au service (secondes)';

  @override
  String get daemonHealthCheckInterval => 'Intervalle de vérification';

  @override
  String get daemonHealthCheckIntervalSubtitle =>
      'Intervalle entre les vérifications de l\'état du service (secondes)';

  @override
  String get commonRefresh => 'Actualiser';

  @override
  String get commonClose => 'Fermer';

  @override
  String get commonClear => 'Effacer';

  @override
  String commonErrorDetails(String error) {
    return 'Erreur : $error';
  }

  @override
  String get nodesTitle => 'Nœuds';

  @override
  String get nodesAgentRuntimes => 'Environnements d\'agents';

  @override
  String get nodesNoAgentRuntimes => 'Aucun environnement d\'agent détecté';

  @override
  String get nodesSupportProviders => 'Fournisseurs de modèles d\'appoint';

  @override
  String get nodesNoSupportProviders =>
      'Aucun fournisseur de modèles d\'appoint détecté';

  @override
  String get nodesTailscaleDevices => 'Appareils Tailscale';

  @override
  String get nodesNoTailscaleDevices => 'Aucun appareil Tailscale détecté';

  @override
  String nodesLoadError(String error) {
    return 'Impossible de charger les données de découverte : $error';
  }

  @override
  String get nodesRuntimeSwitchNotAvailable =>
      'Les environnements découverts sont affichés à titre d\'information. Changer d\'environnement d\'agent depuis cet écran n\'est pas encore disponible.';

  @override
  String get channelDetailsTitle => 'Détails du canal';

  @override
  String get channelNotFound => 'Canal introuvable';

  @override
  String get channelBadgeNew => 'Nouveau';

  @override
  String get channelBadgeRead => 'Lu';

  @override
  String get channelStatistics => 'Statistiques';

  @override
  String get channelMessages => 'Messages';

  @override
  String get channelPlatform => 'Plateforme';

  @override
  String get channelPlatformUnknown => 'Inconnue';

  @override
  String get channelLastActivity => 'Dernière activité';

  @override
  String get channelNever => 'Jamais';

  @override
  String get channelControls => 'Commandes';

  @override
  String get channelStart => 'Démarrer le canal';

  @override
  String get channelStop => 'Arrêter le canal';

  @override
  String get channelReconnect => 'Reconnecter';

  @override
  String get channelViewLogs => 'Voir les journaux';

  @override
  String get channelActionNotAvailable => 'Pas encore disponible';

  @override
  String get channelControlsNotAvailable =>
      'Les commandes par canal ne sont pas encore disponibles. Gérez la passerelle depuis l\'écran Instances.';

  @override
  String get channelGatewayProfileCurrent =>
      'Profil de passerelle actif (actuel)';

  @override
  String get channelGatewayProfile => 'Profil de passerelle';

  @override
  String get channelJustNow => 'À l\'instant';

  @override
  String channelMinutesAgo(int minutes) {
    return 'il y a $minutes min';
  }

  @override
  String channelHoursAgo(int hours) {
    return 'il y a $hours h';
  }

  @override
  String channelDaysAgo(int days) {
    return 'il y a $days j';
  }

  @override
  String get usageTitle => 'Utilisation';

  @override
  String get usageActiveConcurrency => 'Requêtes simultanées actives';

  @override
  String usageOfLimit(int limit) {
    return 'sur $limit';
  }

  @override
  String get usageConcurrencySubtitle => 'Requêtes en cours de traitement';

  @override
  String get usageConcurrencyUtilization => 'Utilisation de la simultanéité';

  @override
  String get usageDefaultLimitsNote =>
      'Les limites sont des valeurs par défaut intégrées pour chaque modèle, pas les limites réelles de votre fournisseur.';

  @override
  String get usageNotAvailableYet =>
      'Le débit de requêtes, le débit de jetons et l\'historique d\'utilisation ne sont pas encore disponibles.';

  @override
  String get usageNoActiveModels => 'Aucun modèle actif';

  @override
  String get usagePerModelConcurrency => 'Simultanéité par modèle';

  @override
  String get logsTitle => 'Journaux';

  @override
  String get logsExport => 'Exporter les journaux';

  @override
  String get logsServiceUnavailable => 'Service de journalisation indisponible';

  @override
  String logsExportedTo(String path) {
    return 'Journaux exportés vers $path';
  }

  @override
  String get logsCopied => 'Journaux copiés dans le presse-papiers';

  @override
  String get logsNoneFound => 'Aucune entrée de journal trouvée';

  @override
  String get logsAdjustFilters => 'Essayez de modifier vos filtres';

  @override
  String get logsNoneAvailable => 'Aucune entrée de journal disponible';

  @override
  String logsLoadFailed(String error) {
    return 'Impossible de charger les journaux : $error';
  }

  @override
  String get logsSearchHint => 'Rechercher dans les journaux…';

  @override
  String get logsSeverity => 'Gravité';

  @override
  String get logsSource => 'Source';

  @override
  String get logsClearAll => 'Tout effacer';

  @override
  String get logsViewDetails => 'Voir les détails';

  @override
  String get logsDetailsTitle => 'Détails de l\'entrée';

  @override
  String get logsTimestamp => 'Horodatage';

  @override
  String get logsMessage => 'Message';

  @override
  String get logsError => 'Erreur';

  @override
  String get logsStackTrace => 'Pile d\'appels';

  @override
  String get logsFilterBySource => 'Filtrer par source';

  @override
  String logsDetailLabel(String label) {
    return '$label :';
  }

  @override
  String get commonRemove => 'Retirer';

  @override
  String get commonSave => 'Enregistrer';

  @override
  String get commonUnknownError => 'Erreur inconnue';

  @override
  String commonFieldLabel(String label) {
    return '$label :';
  }

  @override
  String get commonStatus => 'État';

  @override
  String get commonError => 'Erreur';

  @override
  String get commonActions => 'Actions';

  @override
  String get commonName => 'Nom';

  @override
  String get commonType => 'Type';

  @override
  String get commonMessages => 'Messages';

  @override
  String get commonNever => 'Jamais';

  @override
  String get timeJustNow => 'À l\'instant';

  @override
  String timeSecondsAgo(int seconds) {
    return 'il y a $seconds s';
  }

  @override
  String timeMinutesAgo(int minutes) {
    return 'il y a $minutes min';
  }

  @override
  String timeHoursAgo(int hours) {
    return 'il y a $hours h';
  }

  @override
  String timeDaysAgo(int days) {
    return 'il y a $days j';
  }

  @override
  String get agentsTitle => 'Agents';

  @override
  String get agentsAdd => 'Ajouter un agent';

  @override
  String get agentsTabRegistry => 'Registre';

  @override
  String get agentsTabMonitor => 'Suivi';

  @override
  String get agentsTabAudit => 'Audit';

  @override
  String get agentsAuditTitle => 'Journal d\'audit des actions d\'agent';

  @override
  String get agentsAuditUnavailable =>
      'Le journal d\'audit local n\'est pas disponible sur cette plateforme';

  @override
  String get agentsAuditEmptyTitle => 'Aucune action d\'agent enregistrée';

  @override
  String get agentsAuditEmptyMessage =>
      'Les lectures, écritures et appels d\'outils des agents apparaîtront ici et resteront sur cet appareil jusqu\'à exportation.';

  @override
  String agentsAuditShowing(int count) {
    return 'Affichage de $count entrées d\'audit locales';
  }

  @override
  String get agentsAuditExportJson => 'Exporter JSON';

  @override
  String get agentsAuditExportCsv => 'Exporter CSV';

  @override
  String agentsAuditExported(String filename) {
    return 'Journal d\'audit enregistré sous $filename';
  }

  @override
  String agentsAuditExportFailed(String error) {
    return 'Impossible d\'exporter le journal d\'audit : $error';
  }

  @override
  String get agentsAuditDataTouched => 'Données touchées';

  @override
  String get agentsAuditAuthorizedBy => 'Autorisé par';

  @override
  String get agentsAuditAgent => 'Agent';

  @override
  String get agentsEmptyTitle => 'Aucun agent enregistré';

  @override
  String get agentsEmptyMessage =>
      'Les agents apparaîtront ici une fois enregistrés';

  @override
  String get agentsNoTask => 'Aucune tâche assignée';

  @override
  String agentsActivityCompleted(String task) {
    return 'Terminé : $task';
  }

  @override
  String agentsActivityFailed(String error) {
    return 'Échec : $error';
  }

  @override
  String agentsActivityStarted(String task) {
    return 'Démarré : $task';
  }

  @override
  String get agentsActivityTaskFallback => 'tâche';

  @override
  String get agentsActivityErrorFallback => 'erreur inconnue';

  @override
  String get agentsRegistryUnavailable =>
      'Le registre des agents n\'est pas disponible tant que le serveur API n\'est pas connecté';

  @override
  String get agentsRegisterFailed => 'Impossible d\'enregistrer l\'agent';

  @override
  String agentsRegistered(String name) {
    return '$name enregistré';
  }

  @override
  String agentsEditTitle(String name) {
    return 'Modifier $name';
  }

  @override
  String agentsUpdateFailed(String name) {
    return 'Impossible de mettre à jour $name';
  }

  @override
  String agentsUpdated(String name) {
    return '$name mis à jour';
  }

  @override
  String agentsRemoveFailed(String name) {
    return 'Impossible de retirer $name';
  }

  @override
  String agentsRemoved(String name) {
    return '$name retiré';
  }

  @override
  String get agentsStatLastActive => 'Dernière activité';

  @override
  String get agentsStatusOnline => 'EN LIGNE';

  @override
  String get agentsStatusBusy => 'OCCUPÉ';

  @override
  String get agentsStatusOffline => 'HORS LIGNE';

  @override
  String get agentsStatusError => 'ERREUR';

  @override
  String get agentsTotal => 'Agents au total';

  @override
  String get agentsErrors => 'Erreurs';

  @override
  String get agentsNoActivityTitle => 'Aucune activité récente';

  @override
  String get agentsNoActivityMessage => 'L\'activité des agents apparaîtra ici';

  @override
  String get agentsPause => 'Mettre l\'agent en pause';

  @override
  String get agentsResume => 'Reprendre l\'agent';

  @override
  String get agentsRestart => 'Redémarrer l\'agent';

  @override
  String get agentsEditConfig => 'Modifier la configuration';

  @override
  String get agentsRemove => 'Retirer l\'agent';

  @override
  String agentsRemoveConfirm(String name) {
    return 'Voulez-vous vraiment retirer $name ?';
  }

  @override
  String get agentsRegisterTitle => 'Enregistrer un agent';

  @override
  String get agentsRegister => 'Enregistrer';

  @override
  String get agentsIdsRequired =>
      'L\'identifiant du sous-agent et celui de l\'agent parent sont obligatoires';

  @override
  String get agentsSubagentId => 'Identifiant du sous-agent';

  @override
  String get agentsParentId => 'Identifiant de l\'agent parent';

  @override
  String get agentsDisplayLabel => 'Nom affiché';

  @override
  String get agentsTaskDescription => 'Description de la tâche';

  @override
  String get agentDetailTitle => 'Détails de l\'agent';

  @override
  String get agentDetailNotFound => 'Agent introuvable';

  @override
  String agentDetailIdValue(String id) {
    return 'Identifiant : $id';
  }

  @override
  String get agentDetailActivity => 'Activité';

  @override
  String get agentDetailLastUpdate => 'Dernière mise à jour';

  @override
  String get agentDetailStart => 'Démarrer';

  @override
  String get agentDetailStop => 'Arrêter';

  @override
  String get agentDetailRestart => 'Redémarrer';

  @override
  String get agentDetailInformation => 'Informations';

  @override
  String get agentControlNotAvailable =>
      'Le contrôle des agents n\'est pas encore disponible pour cet environnement d\'exécution';

  @override
  String get agentDetailId => 'Identifiant';

  @override
  String get agentStateIdle => 'Inactif';

  @override
  String get agentStateStarting => 'Démarrage…';

  @override
  String get agentStateRunning => 'En cours';

  @override
  String get agentStateStopping => 'Arrêt…';

  @override
  String get agentStateError => 'Erreur';

  @override
  String get agentStateOffline => 'Hors ligne';

  @override
  String get sessionsTitle => 'Sessions';

  @override
  String get sessionsRefresh => 'Actualiser les sessions';

  @override
  String get sessionsEmptyTitle => 'Aucune session';

  @override
  String get sessionsEmptyMessage =>
      'Aucune session active dans cette catégorie.';

  @override
  String get sessionsDetailsTitle => 'Détails de la session';

  @override
  String get sessionsId => 'Identifiant de session';

  @override
  String get sessionsUserOrAgent => 'Utilisateur ou agent';

  @override
  String sessionsDurationHoursMinutes(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String sessionsDurationMinutesSeconds(int minutes, int seconds) {
    return '$minutes min $seconds s';
  }

  @override
  String sessionsDurationSeconds(int seconds) {
    return '$seconds s';
  }

  @override
  String get sessionsTerminateTitle => 'Mettre fin à la session';

  @override
  String sessionsTerminateConfirm(String id, String who) {
    return 'Voulez-vous vraiment mettre fin à la session $id ?\n\n$who sera déconnecté. Cette action est irréversible.';
  }

  @override
  String get sessionsServiceUnavailable => 'Service des sessions indisponible';

  @override
  String sessionsTerminated(String id) {
    return 'Session $id terminée';
  }

  @override
  String sessionsTerminateFailed(String id) {
    return 'Impossible de mettre fin à la session $id';
  }

  @override
  String get sessionsTerminate => 'Mettre fin';

  @override
  String get sessionsViewDetails => 'Voir les détails';

  @override
  String get sessionsTerminateTooltip => 'Mettre fin à la session';

  @override
  String get channelsTitle => 'Canaux';

  @override
  String get channelsRefresh => 'Actualiser les canaux';

  @override
  String channelsLoadError(String error) {
    return 'Impossible de charger les canaux : $error';
  }

  @override
  String get channelsEmptyTitle => 'Aucun canal';

  @override
  String get channelsEmptyMessage =>
      'Aucun canal de communication n\'est disponible pour le moment.';

  @override
  String channelsMessageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages',
      one: '$count message',
    );
    return '$_temp0';
  }

  @override
  String get homeSettings => 'Paramètres';

  @override
  String get homeNoAgentTitle => 'Aucun agent connecté';

  @override
  String get homeNoAgentBanner =>
      'Configurez un environnement d\'agent dans les Paramètres pour activer les réponses de l\'IA et le contrôle de l\'ordinateur.';

  @override
  String get homeStatusConfigured => 'Configuré';

  @override
  String get homeStatusOffline => 'Hors ligne';

  @override
  String get homeNoAgentStandalone =>
      'Configurez un environnement d\'agent dans les Paramètres pour commencer, ou utilisez l\'avatar et les fonctions locales hors ligne.';

  @override
  String get homeOpenSettings => 'Ouvrir les paramètres';

  @override
  String get homeConfigureManually => 'Configurer la connexion manuellement';

  @override
  String homeMessagePlaceholder(String name) {
    return 'Écrire à $name…';
  }

  @override
  String get homePillarAvatar => 'Avatar';

  @override
  String get homePillarTools => 'Outils';

  @override
  String get homePillarMood => 'Humeur';

  @override
  String homeMoodTitle(String possessive, String name) {
    return 'Humeur de l\'agent $name';
  }

  @override
  String get homeMoodNotReady =>
      'Le moteur de personnalité n\'est pas encore prêt.';

  @override
  String homeMoodAgent(String name) {
    return 'Agent : $name';
  }

  @override
  String get homeTraitFormality => 'Formalité';

  @override
  String get homeTraitHumor => 'Humour';

  @override
  String get homeTraitEnthusiasm => 'Enthousiasme';

  @override
  String get homeTraitEmpathy => 'Empathie';

  @override
  String homeMoodEvolution(String stage) {
    return 'Évolution : $stage';
  }

  @override
  String homeToolsTitle(String name) {
    return 'Ce que l\'agent $name peut faire';
  }

  @override
  String get homeToolsSubtitle =>
      'Selon ce que signale votre environnement d\'agent connecté';

  @override
  String get homeToolDesktop => 'Contrôle de l\'ordinateur';

  @override
  String get homeToolDesktopDescription =>
      'Cliquer, taper, faire défiler et glisser sur votre ordinateur';

  @override
  String get homeToolVision => 'Vision';

  @override
  String get homeToolVisionDescription => 'Voir et analyser votre écran';

  @override
  String get homeToolVoice => 'Voix';

  @override
  String get homeToolVoiceDescription => 'Parler et écouter';

  @override
  String get homeToolWebSearch => 'Recherche web';

  @override
  String get homeToolWebSearchDescription =>
      'Chercher et extraire du contenu web';

  @override
  String get homeToolRequiresAgent => 'Nécessite la connexion d\'un agent';

  @override
  String get homeToolCode => 'Exécution de code';

  @override
  String get homeToolCodeDescription =>
      'Exécuter des scripts Python, shell et Dart';

  @override
  String get homeToolAvailable => 'disponible';

  @override
  String get homeToolUnavailable => 'indisponible';

  @override
  String get homeToolNotReported =>
      'Votre environnement d\'agent ne signale pas cet outil';

  @override
  String get brainInsightsTitle => 'Aperçu du cerveau';

  @override
  String get brainInsightsJournalTitle => 'Journal d\'activité de l\'agent';

  @override
  String get brainInsightsJournalSubtitle =>
      'Actions de votre agent, enregistrées sur cet appareil.';

  @override
  String get brainInsightsEmpty =>
      'Aucune action d\'agent enregistrée pour l\'instant. L\'utilisation d\'outils dans la discussion apparaît ici.';

  @override
  String get brainInsightsLoadError =>
      'Impossible de lire le journal d\'activité.';

  @override
  String get brainInsightsUnavailable =>
      'Le journal d\'activité n\'est pas disponible sur cet appareil.';

  @override
  String constructionLinkOpenFailed(String url) {
    return 'Impossible d\'ouvrir $url';
  }

  @override
  String get mobileConnectTitle => 'Connecter ce téléphone';

  @override
  String get mobileConnectIntro =>
      'Votre application de bureau est le concentrateur. Ce téléphone n\'installe pas Hermes : il rejoint ce concentrateur.';

  @override
  String get mobileTailscaleTitle => 'Auto-hébergé via Tailscale';

  @override
  String get mobileTailscaleDescription =>
      'Joignez le concentrateur de bureau sur votre tailnet. Installez d\'abord Tailscale sur ce téléphone.';

  @override
  String get mobileHubHostLabel => 'Nom MagicDNS Tailscale de l\'ordinateur';

  @override
  String get mobileHubHostHelper =>
      'Même tailnet que l\'ordinateur. Android n\'autorise le texte en clair que vers *.ts.net.';

  @override
  String get mobileHubConnect => 'Se connecter au concentrateur de bureau';

  @override
  String get mobileHubTokenLabel => 'Jeton du concentrateur';

  @override
  String get mobileHubTokenHelper =>
      'Copiez-le dans Réglages → Connexions → Accès distant au concentrateur sur l\'ordinateur. Nécessaire pour la conversation via un concentrateur distant.';

  @override
  String get mobileHubRemoteAccessNote =>
      'Par défaut, le concentrateur de bureau n\'accepte que cet ordinateur. Sur le PC, ouvrez Réglages → Connexions et activez l\'accès distant au concentrateur, redémarrez l\'application de bureau, puis saisissez son jeton ici.';

  @override
  String get welcomeSubtitle =>
      'Votre compagnon d\'agent.\nEntièrement hors ligne jusqu\'à ce que vous décidiez de vous connecter.';

  @override
  String get welcomeHint =>
      'Écrivez un message ci-dessous ou tapez /new pour repartir de zéro. Connectez un environnement d\'agent dans les Paramètres pour obtenir les réponses de l\'IA et les fonctions d\'agent.';

  @override
  String get messageInputPlaceholder => 'Écrivez votre message…';

  @override
  String get messageInputNewChat => 'Nouvelle conversation';

  @override
  String get messageInputNoModels => 'Aucun modèle disponible';

  @override
  String get messageInputSelectModel => 'Choisir un modèle';

  @override
  String get messageCopied => 'Copié dans le presse-papiers';

  @override
  String get commonStart => 'Démarrer';

  @override
  String get commonStop => 'Arrêter';

  @override
  String get commonRestart => 'Redémarrer';

  @override
  String get commonDelete => 'Supprimer';

  @override
  String get commonEdit => 'Modifier';

  @override
  String get commonCreate => 'Créer';

  @override
  String get commonEnable => 'Activer';

  @override
  String get commonDisable => 'Désactiver';

  @override
  String get commonDescription => 'Description';

  @override
  String get commonCategory => 'Catégorie';

  @override
  String get commonApply => 'Appliquer';

  @override
  String get cronTitle => 'Tâches planifiées';

  @override
  String get cronAddJob => 'Ajouter une tâche';

  @override
  String get cronEmptyTitle => 'Aucune tâche planifiée';

  @override
  String get cronEmptyMessage =>
      'Créez des tâches planifiées pour automatiser l\'entretien';

  @override
  String cronTriggered(String name) {
    return 'Lancée : $name';
  }

  @override
  String cronRunFailed(String name) {
    return 'Impossible de lancer : $name';
  }

  @override
  String get cronDeleteTitle => 'Supprimer la tâche planifiée';

  @override
  String cronDeleteConfirm(String name) {
    return 'Voulez-vous vraiment supprimer « $name » ? Cette action est irréversible.';
  }

  @override
  String get cronDeleted => 'Tâche supprimée';

  @override
  String get cronDeleteFailed => 'Impossible de supprimer la tâche';

  @override
  String get cronEditTitle => 'Modifier la tâche planifiée';

  @override
  String get cronCreateTitle => 'Créer une tâche planifiée';

  @override
  String get cronJobName => 'Nom de la tâche';

  @override
  String get cronJobNameHint => 'ex. : Résumé quotidien';

  @override
  String get cronJobNameRequired => 'Entrez un nom de tâche';

  @override
  String get cronSchedule => 'Expression de planification ou intervalle';

  @override
  String get cronScheduleHint => 'ex. : 30m, every 2h ou 0 9 * * *';

  @override
  String get cronScheduleRequired => 'Entrez une planification';

  @override
  String get cronExecutionMode => 'Mode d\'exécution';

  @override
  String get cronModeAgent => 'Agent IA';

  @override
  String get cronModeScript => 'Script seulement (surveillance)';

  @override
  String get cronPrompt => 'Consigne pour l\'agent';

  @override
  String get cronPromptHint =>
      'Décrivez la tâche que l\'agent doit effectuer régulièrement…';

  @override
  String get cronPromptRequired => 'Entrez une consigne ou joignez un script';

  @override
  String get cronScriptRequiredLabel => 'Fichier de script (obligatoire)';

  @override
  String get cronScriptOptionalLabel => 'Fichier de script (facultatif)';

  @override
  String get cronScriptHint => 'ex. : backup-vault.sh';

  @override
  String get cronScriptHelper =>
      'Les scripts doivent se trouver dans ~/.hermes/scripts/';

  @override
  String get cronScriptRequired =>
      'Un fichier de script est obligatoire en mode surveillance';

  @override
  String get cronWorkdir => 'Dossier de travail (facultatif)';

  @override
  String get cronWorkdirHint => 'Chemin absolu du dossier du projet';

  @override
  String get cronWorkdirHelper =>
      'Ajoute le contexte AGENTS.md/CLAUDE.md du projet';

  @override
  String get cronUpdated => 'Tâche mise à jour';

  @override
  String get cronCreated => 'Tâche créée';

  @override
  String get cronSaveFailed => 'Impossible d\'enregistrer la tâche planifiée';

  @override
  String get cronScheduleLabel => 'Planification';

  @override
  String get cronNextRun => 'Prochaine exécution';

  @override
  String get cronLastRun => 'Dernière exécution';

  @override
  String get cronMode => 'Mode';

  @override
  String get cronModeWatchdog => 'Surveillance (sans agent)';

  @override
  String get cronWorkdirLabel => 'Dossier de travail';

  @override
  String get cronRunNow => 'Exécuter maintenant';

  @override
  String get skillsTitle => 'Compétences';

  @override
  String get skillsRegisterTitle => 'Enregistrer une compétence';

  @override
  String get skillsTabRegistry => 'Registre';

  @override
  String get skillsTabCategories => 'Catégories';

  @override
  String get skillsEmptyTitle => 'Aucune compétence enregistrée';

  @override
  String get skillsEmptyMessage =>
      'Les compétences apparaîtront ici une fois enregistrées';

  @override
  String get skillsServiceUnavailable =>
      'Le service des compétences n\'est pas disponible sur cette plateforme';

  @override
  String skillsRegistered(String name) {
    return 'Compétence $name enregistrée';
  }

  @override
  String skillsRegisterFailed(String error) {
    return 'Impossible d\'enregistrer la compétence : $error';
  }

  @override
  String get skillsByCategory => 'Compétences par catégorie';

  @override
  String skillsCountInCategory(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count compétences',
      one: '$count compétence',
    );
    return '$_temp0';
  }

  @override
  String skillsFileCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fichiers',
      one: '$count fichier',
    );
    return '$_temp0';
  }

  @override
  String skillsModified(String when) {
    return 'Modifié $when';
  }

  @override
  String get skillsNameDescriptionRequired =>
      'Le nom et la description sont obligatoires';

  @override
  String skillsCreatesUnder(String directory) {
    return 'Crée SKILL.md dans $directory';
  }

  @override
  String get instancesTitle => 'Instances';

  @override
  String get instancesRefresh => 'Actualiser les instances';

  @override
  String get instancesNotStarted => 'Non démarré';

  @override
  String instancesUptimeDaysHours(int days, int hours) {
    return '$days j $hours h';
  }

  @override
  String get instancesStartFailed => 'Impossible de démarrer la passerelle';

  @override
  String get instancesStopFailed => 'Impossible d\'arrêter la passerelle';

  @override
  String get instancesRestartFailed => 'Impossible de redémarrer la passerelle';

  @override
  String get instancesNoGatewayState => 'Aucun état de passerelle disponible';

  @override
  String get instancesGatewayProcess => 'Processus de la passerelle';

  @override
  String get instancesModelInstances => 'Instances de modèles';

  @override
  String instancesPort(String port) {
    return 'Port $port';
  }

  @override
  String instancesUptime(String uptime) {
    return 'Temps de fonctionnement : $uptime';
  }

  @override
  String get instancesRequests => 'Requêtes';

  @override
  String instancesUtilized(int percent) {
    return '$percent % utilisé';
  }

  @override
  String get instancesHermesEnabledSnack =>
      'Agent Hermes activé — la discussion passera par Hermes';

  @override
  String get instancesHermesDisabledSnack =>
      'Retour à la passerelle par défaut';

  @override
  String instancesHermesApplyFailed(String error) {
    return 'Réglages Hermes enregistrés, mais la connexion n\'a pas pu être changée : $error';
  }

  @override
  String instancesHermesSaveFailed(String error) {
    return 'Impossible d\'enregistrer les réglages Hermes : $error';
  }

  @override
  String get instancesHermesTitle => 'Agent Hermes';

  @override
  String get instancesHermesActive =>
      'Actif — la discussion passe par le serveur API Hermes';

  @override
  String get instancesHermesInactive =>
      'Désactivé — utilisation de la passerelle Hermes par défaut';

  @override
  String get instancesHermesEnable => 'Activer l\'agent Hermes';

  @override
  String get instancesHermesEnableSubtitle =>
      'Faire passer la discussion par Hermes pour les outils, les fichiers, la recherche web et l\'exécution de code';

  @override
  String get instancesHermesUrl => 'URL de l\'API Hermes';

  @override
  String get instancesApiKeyOptional => 'Clé API (facultative)';

  @override
  String get instancesApiKeyHint =>
      'Laisser vide pour un usage local seulement';

  @override
  String get instancesTestConnection => 'Tester la connexion';

  @override
  String get instancesRuntimeSection => 'Runtime d\'agent';

  @override
  String instancesRuntimeEndpoint(String url) {
    return 'Point d\'accès : $url';
  }

  @override
  String get instancesRuntimeNoRuntime =>
      'Aucun runtime d\'agent n\'est sélectionné. Activez Hermes Agent ci-dessous pour vous connecter.';

  @override
  String get instancesRuntimeControlUnavailable =>
      'Le démarrage et l\'arrêt du runtime d\'agent depuis l\'app ne sont pas encore disponibles. Démarrez-le sur son hôte, puis actualisez.';

  @override
  String get instancesNoModels =>
      'Aucun fournisseur de modèles trouvé sur cet appareil.';

  @override
  String instancesModelsLoadFailed(String error) {
    return 'Impossible d\'analyser les fournisseurs de modèles : $error';
  }

  @override
  String get runtimeStatusConnected => 'Connecté';

  @override
  String get runtimeStatusUnreachable => 'Injoignable';

  @override
  String get runtimeStatusNotConfigured => 'Non configuré';

  @override
  String get overviewTitle => 'Vue d\'ensemble';

  @override
  String get overviewSubtitle =>
      'État du runtime d\'agent, point de connexion de l\'app et bilan de santé rapide.';

  @override
  String get overviewVoiceTitle => 'Compagnon vocal';

  @override
  String get overviewVoiceUnavailable =>
      'Le service de conversation vocale n\'est disponible que sur les versions bureau pour l\'instant.';

  @override
  String get overviewAccessTitle => 'Accès au runtime';

  @override
  String get overviewAccessDescription =>
      'Où l\'app se connecte et si elle envoie une clé API.';

  @override
  String get overviewRuntime => 'Runtime';

  @override
  String get overviewNoRuntime => 'Aucun runtime d\'agent sélectionné';

  @override
  String get overviewRuntimeUrl => 'URL du runtime';

  @override
  String get overviewApiKey => 'Clé API';

  @override
  String get overviewApiKeySet => 'Définie';

  @override
  String get overviewApiKeyNotSet => 'Non définie';

  @override
  String get overviewCheckConnection => 'Vérifier la connexion';

  @override
  String get overviewSnapshotTitle => 'Instantané';

  @override
  String get overviewSnapshotDescription =>
      'Résultat de la dernière vérification de santé depuis cet écran.';

  @override
  String get overviewStatus => 'État';

  @override
  String get overviewLastChecked => 'Dernière vérification';

  @override
  String get overviewNotCheckedYet => 'Pas encore vérifié';

  @override
  String get overviewModelsReported => 'Modèles signalés';

  @override
  String get overviewLastError => 'Dernière erreur';

  @override
  String get commonBack => 'Retour';

  @override
  String get commonReset => 'Réinitialiser';

  @override
  String get commonSelect => 'Choisir';

  @override
  String get avatarStateIdle => 'Au repos';

  @override
  String get avatarStateThinking => 'Réflexion';

  @override
  String get avatarStateWorking => 'Au travail';

  @override
  String get avatarStateHappy => 'Content';

  @override
  String get avatarSizeSmall => 'Petit';

  @override
  String get avatarSizeMedium => 'Moyen';

  @override
  String get avatarSizeLarge => 'Grand';

  @override
  String get avatarGlowEffect => 'Effet lumineux';

  @override
  String get avatarGlowSubtitle =>
      'Activer un halo lumineux pulsé autour de l\'avatar';

  @override
  String get avatarStageCuriousExplorer => 'Explorateur curieux';

  @override
  String get avatarStageCuriousExplorerInitial =>
      'Explorateur curieux (initial)';

  @override
  String get avatarStageKnowledgeSeeker => 'Chercheur de savoir';

  @override
  String get avatarStageWiseCompanion => 'Compagnon sage';

  @override
  String get avatarStageEnlightenedGuide => 'Guide éclairé';

  @override
  String get avatarSettingsTitle => 'Réglages de l\'avatar';

  @override
  String avatarInitFailed(String error) {
    return 'Impossible d\'initialiser le service d\'avatar : $error';
  }

  @override
  String get avatarSaved => 'Réglages de l\'avatar enregistrés';

  @override
  String avatarSaveFailed(String error) {
    return 'Impossible d\'enregistrer les réglages : $error';
  }

  @override
  String get avatarEvolutionReasonMissing =>
      'Indiquez la raison de l\'évolution';

  @override
  String avatarEvolutionApproved(String stage) {
    return 'Évolution vers le stade $stage approuvée ! Votre avatar a évolué.';
  }

  @override
  String avatarEvolutionDenied(String reason) {
    return 'Demande d\'évolution refusée : $reason';
  }

  @override
  String avatarEvolutionFailed(String error) {
    return 'Impossible de demander l\'évolution : $error';
  }

  @override
  String get avatarSaveSettings => 'Enregistrer les réglages';

  @override
  String get avatarLivePreview => 'Aperçu en direct';

  @override
  String avatarStageValue(String stage) {
    return 'Stade : $stage';
  }

  @override
  String get avatarConversations => 'Conversations';

  @override
  String get avatarDepthScore => 'Score de profondeur';

  @override
  String get avatarAgentName => 'Nom de l\'agent';

  @override
  String get avatarAgentNameHint => 'Entrez le nom de l\'agent';

  @override
  String get avatarAgentNameRequired => 'Entrez un nom d\'agent';

  @override
  String get avatarAgentNameTooShort =>
      'Le nom doit comporter au moins 2 caractères';

  @override
  String get avatarAgentNameTooLong =>
      'Le nom doit comporter moins de 50 caractères';

  @override
  String get avatarAgentNameHelp =>
      'Ce nom servira à vous adresser à votre avatar dans les conversations.';

  @override
  String get avatarPersonalityTraits => 'Traits de personnalité';

  @override
  String get avatarPersonalityHelp =>
      'Ajustez ces curseurs pour personnaliser la personnalité de votre avatar. Les changements apparaissent dans l\'aperçu ci-dessus.';

  @override
  String get avatarFormalityDescription => 'Le degré de formalité de l\'avatar';

  @override
  String get avatarHumorDescription => 'Fréquence et intensité de l\'humour';

  @override
  String get avatarEnthusiasmDescription =>
      'Niveau d\'énergie et d\'enthousiasme';

  @override
  String get avatarEmpathyDescription => 'Compréhension et soutien émotionnels';

  @override
  String get avatarAppearance => 'Apparence';

  @override
  String get avatarAppearanceHelp =>
      'Personnalisez le style visuel et l\'animation de votre avatar.';

  @override
  String get avatarAppearanceNotAvailable =>
      'Pas encore disponible : le thème de couleur et le style d\'animation ne sont pas appliqués à l\'avatar.';

  @override
  String get avatarColorTheme => 'Thème de couleur';

  @override
  String get avatarColorPersonality => 'Selon la personnalité';

  @override
  String get avatarColorOceanBlue => 'Bleu océan';

  @override
  String get avatarColorForestGreen => 'Vert forêt';

  @override
  String get avatarColorSunsetOrange => 'Orange coucher de soleil';

  @override
  String get avatarColorRoyalPurple => 'Violet royal';

  @override
  String get avatarColorMonochrome => 'Monochrome';

  @override
  String get avatarAnimationStyle => 'Style d\'animation';

  @override
  String get avatarAnimationBounce => 'Rebond';

  @override
  String get avatarAnimationPulse => 'Pulsation';

  @override
  String get avatarAnimationFloat => 'Flottement';

  @override
  String get avatarAnimationShake => 'Secousse';

  @override
  String get avatarAnimationNone => 'Aucune (statique)';

  @override
  String get avatarSize => 'Taille de l\'avatar';

  @override
  String get avatarAdvancedTitle => 'Personnalisation visuelle avancée';

  @override
  String get avatarAdvancedHelp =>
      'Ajustez la couleur, le type et les effets de votre avatar dans l\'écran de personnalisation.';

  @override
  String get avatarOpenAdvanced => 'Ouvrir la personnalisation avancée';

  @override
  String get avatarAchievements => 'Succès';

  @override
  String get avatarAchievementsHelp =>
      'Consultez vos succès débloqués et suivez votre progression.';

  @override
  String get avatarViewAchievements => 'Voir les succès';

  @override
  String get avatarEvolution => 'Évolution';

  @override
  String get avatarEvolutionHelp =>
      'Faites évoluer votre avatar pour débloquer de nouvelles capacités de personnalité.';

  @override
  String get avatarCurrentStage => 'Stade actuel :';

  @override
  String get avatarEvolveTo => 'Évoluer vers le stade';

  @override
  String get avatarEvolutionReason => 'Raison de l\'évolution';

  @override
  String get avatarEvolutionReasonHint =>
      'Expliquez pourquoi vous voulez faire évoluer votre avatar…';

  @override
  String get avatarRequesting => 'Demande en cours…';

  @override
  String get avatarRequestEvolution => 'Demander l\'évolution';

  @override
  String get avatarReadyToEvolve => 'Prêt à évoluer !';

  @override
  String get avatarEvolutionRequirements => 'Conditions d\'évolution';

  @override
  String get avatarDeepConversations => 'Conversations approfondies';

  @override
  String get avatarAverageNovelty => 'Nouveauté moyenne';

  @override
  String avatarRequirementPercent(int current, int required) {
    return '$current % / $required %';
  }

  @override
  String get avatarCustomizationTitle => 'Personnalisation de l\'avatar';

  @override
  String get avatarCustomizationSaved =>
      'Personnalisation de l\'avatar enregistrée';

  @override
  String get avatarResetTitle => 'Rétablir les valeurs par défaut';

  @override
  String get avatarResetConfirm =>
      'Voulez-vous vraiment rétablir tous les réglages de l\'avatar par défaut ?';

  @override
  String get avatarResetDone => 'Réglages de l\'avatar rétablis par défaut';

  @override
  String get avatarResetTooltip => 'Rétablir les valeurs par défaut';

  @override
  String get avatarSaveCustomization => 'Enregistrer la personnalisation';

  @override
  String get avatarPreview => 'Aperçu de l\'avatar';

  @override
  String get avatarType => 'Type d\'avatar';

  @override
  String get avatarTypeEmoji => 'Émoji';

  @override
  String get avatarColor => 'Couleur de l\'avatar';

  @override
  String get avatarCustomColorSelected => 'Couleur personnalisée choisie';

  @override
  String get avatarUsingPersonalityColors => 'Couleurs selon la personnalité';

  @override
  String get avatarPickColor => 'Choisir une couleur';

  @override
  String get avatarUsePersonalityColors =>
      'Utiliser les couleurs de la personnalité';

  @override
  String get avatarPickColorTitle => 'Choisir la couleur de l\'avatar';

  @override
  String get achievementsTitle => 'Succès';

  @override
  String achievementsLoadFailed(String error) {
    return 'Impossible de charger les succès : $error';
  }

  @override
  String get achievementsUnlockedSection => 'Débloqués';

  @override
  String get achievementsLockedSection => 'Verrouillés';

  @override
  String get achievementsNoneUnlocked =>
      'Aucun succès débloqué pour l\'instant. Commencez à discuter !';

  @override
  String get achievementsProgress => 'Progression des succès';

  @override
  String achievementsUnlockedCount(int unlocked, int total) {
    return '$unlocked sur $total débloqués';
  }

  @override
  String achievementsPercent(int percent) {
    return '$percent %';
  }

  @override
  String achievementsUnlockedWhen(String when) {
    return 'Débloqué $when';
  }

  @override
  String get achievementsToday => 'aujourd\'hui';

  @override
  String get achievementsYesterday => 'hier';

  @override
  String get achievementFirstChat => 'Première conversation';

  @override
  String get achievementFirstChatDescription =>
      'Terminez votre première conversation avec l\'avatar';

  @override
  String get achievementGettingToKnow => 'Faire connaissance';

  @override
  String get achievementDeepThinker => 'Penseur profond';

  @override
  String get achievementConversationalMaster => 'Maître de la conversation';

  @override
  String achievementDeepConversationsDescription(int count) {
    return 'Avoir $count conversations approfondies';
  }

  @override
  String get achievementNoveltySeeker => 'Chercheur de nouveauté';

  @override
  String get achievementNoveltySeekerDescription =>
      'Maintenir une grande nouveauté dans les conversations (60 % ou plus)';

  @override
  String achievementEvolveDescription(String stage) {
    return 'Faire évoluer votre avatar jusqu\'au stade $stage';
  }

  @override
  String get configPageGeneral => 'Général';

  @override
  String get configPageGeneralSubtitle => 'Préférences de l\'application';

  @override
  String get configPageAppearance => 'Apparence';

  @override
  String get configPageAppearanceSubtitle => 'Thème et apparence';

  @override
  String get configPageConnection => 'Connexion';

  @override
  String get configPageConnectionSubtitle => 'Service, maillage et compte';

  @override
  String get configPageLlm => 'Fournisseurs de modèles';

  @override
  String get configPageLlmSubtitle => 'Réglages des fournisseurs de modèles';

  @override
  String get configPageVision => 'Vision';

  @override
  String get configPageVisionSubtitle => 'Outils d\'écran et de vision';

  @override
  String get configPageAvatar => 'Avatar';

  @override
  String get configPageAvatarSubtitle => 'Apparence du compagnon';

  @override
  String get configPageAchievements => 'Succès';

  @override
  String get configPageAchievementsSubtitle => 'Étapes franchies par l\'avatar';

  @override
  String get configPageDesktop => 'Bureau';

  @override
  String get configPageDesktopSubtitle => 'Outils locaux de l\'ordinateur';

  @override
  String get configPageAbout => 'À propos';

  @override
  String get configPagePlans => 'Forfaits';

  @override
  String get configPagePlansSubtitle => 'Options d\'abonnement';

  @override
  String get configPageBrain => 'Analyse du cerveau local';

  @override
  String get configPageBrainSubtitle => 'Activité du cerveau local';

  @override
  String get configPageRoadmap => 'Feuille de route';

  @override
  String get configPageRoadmapSubtitle => 'Ce qui est en cours';

  @override
  String get configTitle => 'Réglages de l\'environnement';

  @override
  String get configBackToChannel => 'Retour au canal de l\'environnement';

  @override
  String get configTabRuntime => 'Environnement';

  @override
  String get configTabApp => 'Application';

  @override
  String get configTabStorage => 'Stockage';

  @override
  String get configTabSystem => 'Système';

  @override
  String configLoadFailed(String error) {
    return 'Impossible de charger la configuration : $error';
  }

  @override
  String get configSaved => 'Configuration enregistrée';

  @override
  String configSaveFailed(String error) {
    return 'Impossible d\'enregistrer la configuration : $error';
  }

  @override
  String get configResetTitle => 'Rétablir les valeurs par défaut';

  @override
  String get configResetBody =>
      'Les préférences de l\'environnement (thème, langue, délais, proxy, options de développement) reprennent leurs valeurs par défaut.\n\nLes URL de passerelle, les clés API et les réglages de l\'avatar ne sont pas touchés.';

  @override
  String get configResetDone => 'Configuration rétablie par défaut';

  @override
  String configResetFailed(String error) {
    return 'Impossible de rétablir la configuration : $error';
  }

  @override
  String configExported(String filename) {
    return 'Réglages exportés vers $filename';
  }

  @override
  String configExportFailed(String error) {
    return 'Échec de l\'exportation : $error';
  }

  @override
  String get configImported => 'Réglages importés';

  @override
  String configImportFailed(String error) {
    return 'Échec de l\'importation : $error';
  }

  @override
  String get configRuntimeNone => 'Aucun';

  @override
  String get configActiveRuntime => 'Environnement d\'agent actif';

  @override
  String configSecureChannelRuntime(String runtime) {
    return 'Environnement du canal sécurisé : $runtime';
  }

  @override
  String get configNoRuntime =>
      'Aucun environnement sélectionné — choisissez-en un ci-dessous';

  @override
  String get configAgentRuntime => 'Environnement d\'agent';

  @override
  String get configAgentRuntimeHelper =>
      'Choisissez l\'environnement utilisé par le canal sécurisé';

  @override
  String configRuntimeSet(String runtime) {
    return 'Environnement actif : $runtime';
  }

  @override
  String get configRuntimeCleared => 'Environnement retiré';

  @override
  String get configSupportProviders => 'Fournisseurs de modèles d\'appoint';

  @override
  String get configSupportProvidersSubtitle =>
      'Aides facultatives pour la mémoire, les résumés, le nettoyage OCR et les tâches de fond';

  @override
  String get configSupportProvidersNote =>
      'Les fournisseurs d\'appoint ne peuvent ni terminer la configuration ni recevoir le contrôle de l\'ordinateur, sauf s\'ils passent par un environnement d\'agent.';

  @override
  String get configWindow => 'Fenêtre';

  @override
  String get configCloseToTray =>
      'Rester dans la zone de notification à la fermeture';

  @override
  String get configCloseToTraySubtitle =>
      'Si désactivé, fermer la fenêtre quitte l\'application.';

  @override
  String get configNotAvailableYetNote =>
      'Pas encore disponible : langue, notifications, proxy, délais des requêtes, sécurité, historique et options de développement. L\'application n\'offre pas ces réglages tant qu\'elle ne peut pas les appliquer.';

  @override
  String get configAppearance => 'Apparence';

  @override
  String get configTheme => 'Thème';

  @override
  String get configCacheManagement => 'Gestion du cache';

  @override
  String get configClearCacheNow => 'Vider le cache maintenant';

  @override
  String get configApplication => 'Application';

  @override
  String get configVersion => 'Version';

  @override
  String configVersionValue(String version, String build) {
    return '$version (build $build)';
  }

  @override
  String get configPlatform => 'Plateforme';

  @override
  String get configDartVersion => 'Version de Dart';

  @override
  String get configSettingsPages => 'Pages de réglages';

  @override
  String get configPaths => 'Chemins';

  @override
  String get configAppPath => 'Chemin de l\'application';

  @override
  String get configConfigPath => 'Chemin de la configuration';

  @override
  String get configDataPath => 'Chemin des données';

  @override
  String get configWorkingDirectory => 'Dossier de travail';

  @override
  String get configSoftwareUpdates => 'Mises à jour';

  @override
  String get configCheckingUpdates => 'Recherche de mises à jour…';

  @override
  String get configDownloadingUpdate => 'Téléchargement de la mise à jour…';

  @override
  String get configInstallingUpdate => 'Installation de la mise à jour…';

  @override
  String configUpdateAvailable(String version) {
    return 'Mise à jour disponible : $version';
  }

  @override
  String configCurrentVersion(String version) {
    return 'Version actuelle : $version';
  }

  @override
  String get configDownloadUpdate => 'Télécharger la mise à jour';

  @override
  String get configViewChangelog => 'Voir les nouveautés';

  @override
  String get configUpdateReady => 'Mise à jour prête à installer';

  @override
  String get configInstallRestart => 'Installer et redémarrer';

  @override
  String get configUpToDate => 'À jour';

  @override
  String get configCheckNow => 'Vérifier maintenant';

  @override
  String get configExport => 'Exporter';

  @override
  String get configImport => 'Importer';

  @override
  String get configClearCacheTitle => 'Vider le cache';

  @override
  String get configCacheUnit => 'Mo';

  @override
  String configClearCacheConfirmMeasured(String size) {
    return 'Supprimer l\'audio de synthèse vocale et les images en cache ? ($size sur le disque)';
  }

  @override
  String configCacheClearedFreed(String size) {
    return 'Cache vidé ($size libérés)';
  }

  @override
  String configCacheClearFailed(String error) {
    return 'Impossible de vider le cache : $error';
  }

  @override
  String get configLocalAgentData => 'Données locales de l\'agent';

  @override
  String get configLocalAgentDataSubtitle =>
      'Exporter ou supprimer définitivement les données de l\'agent sur cet appareil (conversations, mémoires, journaux). L\'exportation est un fichier JSON simple, non chiffré : gardez-le privé, ou utilisez la sauvegarde chiffrée de l\'agent ci-dessus. L\'effacement local prend quelques secondes ; la suppression du compte cloud est séparée.';

  @override
  String get configExportLocalAgentData =>
      'Exporter toutes les données locales (JSON non chiffré)';

  @override
  String get configDeleteLocalAgentData =>
      'Supprimer toutes les données locales';

  @override
  String get configDeleteLocalAgentDataTitle =>
      'Supprimer toutes les données locales de l\'agent ?';

  @override
  String get configDeleteLocalAgentDataConfirm =>
      'Cela supprime définitivement les données de l\'agent sur cet appareil : la base locale, le stockage chiffré des conversations, les fichiers Markdown de l\'avatar dans le dossier de compétences de l\'agent et les captures temporaires de l\'application. Votre runtime d\'agent garde sa propre copie de la conversation ; l\'application n\'importera plus les messages antérieurs à l\'effacement, mais ne peut pas les supprimer du runtime. Les données du compte cloud ne sont pas touchées. Cette action est irréversible.';

  @override
  String get configDeleteLocalAgentDataAction => 'Supprimer définitivement';

  @override
  String configLocalAgentDataExported(String filename) {
    return 'Données locales de l\'agent exportées vers $filename';
  }

  @override
  String configLocalAgentDataExportFailed(String error) {
    return 'Échec de l\'exportation des données locales : $error';
  }

  @override
  String configLocalAgentDataDeleted(int durationMs) {
    return 'Données locales de l\'agent supprimées et vérifiées vides ($durationMs ms)';
  }

  @override
  String configLocalAgentDataDeleteFailed(String error) {
    return 'Échec de la suppression des données locales : $error';
  }

  @override
  String get configLocalAgentDataDeleteIncomplete =>
      'La suppression s\'est terminée mais la vérification a trouvé des lignes restantes. Consultez les diagnostics de stockage.';

  @override
  String get configAgentBackup => 'Sauvegarde de l\'agent';

  @override
  String get configAgentBackupSubtitle =>
      'Enregistre l\'état propre de l\'agent dans un fichier chiffré pour le récupérer après une réinstallation ou un changement d\'ordinateur : conversations, mémoires, personnalité et identité, journal des actions, et réglages de reconnexion à Hermes (adresse seulement). Le fichier est chiffré avec une phrase secrète que vous choisissez ; si vous la perdez, la sauvegarde ne peut pas être restaurée. Il n\'inclut jamais de clés d\'API, de jetons ni de mots de passe, ni les données d\'affaires ou les documents.';

  @override
  String get configAgentBackupPassphraseTitle =>
      'Protéger cette sauvegarde par une phrase secrète';

  @override
  String get configAgentBackupPassphraseIntro =>
      'Le fichier de sauvegarde est chiffré avec une clé dérivée de votre phrase secrète. La phrase secrète n\'est enregistrée nulle part et n\'est pas écrite dans le fichier.';

  @override
  String get configAgentBackupPassphraseWarning =>
      'Si vous perdez cette phrase secrète, cette sauvegarde ne pourra pas être restaurée. Elle ne peut être ni récupérée ni réinitialisée, ni par vous ni par personne d\'autre.';

  @override
  String get configAgentBackupPassphraseLabel => 'Phrase secrète';

  @override
  String get configAgentBackupPassphraseConfirmLabel =>
      'Confirmer la phrase secrète';

  @override
  String configAgentBackupPassphraseTooShort(int min) {
    return 'Utilisez au moins $min caractères.';
  }

  @override
  String get configAgentBackupPassphraseMismatch =>
      'Les deux phrases secrètes ne correspondent pas.';

  @override
  String get configAgentBackupPassphraseShow => 'Afficher la phrase secrète';

  @override
  String get configAgentBackupPassphraseHide => 'Masquer la phrase secrète';

  @override
  String get configAgentBackupCreateAction => 'Créer la sauvegarde chiffrée';

  @override
  String get configAgentBackupRestorePassphraseTitle =>
      'Saisissez la phrase secrète de la sauvegarde';

  @override
  String get configAgentBackupRestorePassphraseHelp =>
      'Saisissez la phrase secrète choisie lors de la création de cette sauvegarde. Si elle est perdue, la sauvegarde ne peut pas être restaurée.';

  @override
  String get configAgentBackupUnlockAction => 'Déverrouiller';

  @override
  String get configAgentBackupWrongPassphrase =>
      'Phrase secrète incorrecte, ou fichier de sauvegarde modifié ou endommagé. Rien n\'a été restauré.';

  @override
  String get configAgentBackupWorking =>
      'En cours... cela prend quelques secondes.';

  @override
  String get configAgentBackupLegacyTitle =>
      'Cette sauvegarde n\'est pas chiffrée';

  @override
  String get configAgentBackupLegacyWarning =>
      'Ce fichier a été créé par une version plus ancienne de l\'application et n\'est pas chiffré : quiconque en obtient une copie peut lire vos conversations et vos mémoires. Vous pouvez quand même le restaurer pour ne pas perdre vos données. Ensuite, créez une nouvelle sauvegarde chiffrée et supprimez ce fichier. Les nouvelles sauvegardes sont toujours chiffrées.';

  @override
  String get configAgentBackupLegacyAction => 'Restaurer quand même';

  @override
  String get configAgentBackupNow => 'Sauvegarder l\'agent';

  @override
  String get configAgentBackupRestore => 'Restaurer l\'agent depuis un fichier';

  @override
  String get configAgentBackupNever =>
      'Aucune sauvegarde de l\'agent pour l\'instant.';

  @override
  String configAgentBackupLastOk(String time) {
    return 'Dernière sauvegarde réussie de l\'agent : $time';
  }

  @override
  String configAgentBackupLastFailed(String error) {
    return 'Dernière tentative échouée : $error';
  }

  @override
  String configAgentBackupSaved(String filename) {
    return 'Sauvegarde chiffrée de l\'agent enregistrée dans $filename';
  }

  @override
  String configAgentBackupFailed(String error) {
    return 'Échec de la sauvegarde de l\'agent : $error';
  }

  @override
  String get configAgentBackupRestoreTitle =>
      'Restaurer l\'agent depuis une sauvegarde ?';

  @override
  String configAgentBackupRestoreConfirm(String date, int rows) {
    return 'Cette sauvegarde a été faite le $date et contient $rows enregistrements. La restauration remplace les conversations, mémoires, la personnalité et les réglages de l\'agent de cet appareil par ceux de la sauvegarde. Les secrets ne font pas partie d\'une sauvegarde et ne sont pas modifiés. Cette action est irréversible.';
  }

  @override
  String get configAgentBackupNoAuditHistory =>
      'Cette sauvegarde a été faite avant que le journal des actions soit inclus : elle ne contient aucun historique d\'actions. Le journal des actions de cet appareil reste tel quel.';

  @override
  String get configAgentBackupRestoreAction => 'Restaurer';

  @override
  String get configAgentBackupRestored =>
      'Agent restauré et rechargé. Vos conversations, la personnalité, le thème et la connexion à l\'agent affichent maintenant la sauvegarde.';

  @override
  String get configAgentBackupRestoredRestart =>
      'Agent restauré. Redémarrez l\'application pour l\'appliquer partout.';

  @override
  String configAgentBackupRestoredPartial(String parts) {
    return 'Agent restauré, mais ces éléments n\'ont pas pu être rechargés et affichent encore l\'état précédent : $parts. Redémarrez l\'application pour les appliquer.';
  }

  @override
  String get configAgentBackupChatNotSaved =>
      'Tant que vous n\'avez pas redémarré, les nouveaux messages du chat ne sont pas enregistrés.';

  @override
  String get configAgentBackupPartChat => 'conversations';

  @override
  String get configAgentBackupPartPersonality => 'personnalité';

  @override
  String get configAgentBackupPartTheme => 'thème';

  @override
  String get configAgentBackupPartRuntime => 'connexion à l\'agent';

  @override
  String configAgentBackupRestoreFailed(String error) {
    return 'Échec de la restauration de l\'agent : $error';
  }

  @override
  String get configUpdateMajor =>
      'Version majeure — peut comporter des changements incompatibles';

  @override
  String get configUpdateMinor =>
      'Version mineure — nouvelles fonctions et améliorations';

  @override
  String get configUpdatePatch =>
      'Version corrective — corrections de bogues et de sécurité';

  @override
  String configWhatsNew(String version) {
    return 'Nouveautés de la version $version';
  }

  @override
  String get configNoChangelog => 'Aucune liste des nouveautés disponible';

  @override
  String get configChangelogLoadImage => 'Charger l\'image';

  @override
  String get filesTitle => 'Opérations sur les fichiers';

  @override
  String filesLoadFailed(String error) {
    return 'Impossible de charger le dossier : $error';
  }

  @override
  String get filesNewDirectory => 'Nouveau dossier';

  @override
  String get filesDirectoryName => 'Nom du dossier';

  @override
  String get filesDirectoryNameRequired => 'Entrez un nom de dossier';

  @override
  String filesCreateDirectoryFailed(String error) {
    return 'Impossible de créer le dossier : $error';
  }

  @override
  String get filesNewFile => 'Nouveau fichier';

  @override
  String get filesFileName => 'Nom du fichier';

  @override
  String get filesFileNameRequired => 'Entrez un nom de fichier';

  @override
  String filesCreateFileFailed(String error) {
    return 'Impossible de créer le fichier : $error';
  }

  @override
  String get filesConfirmDelete => 'Confirmer la suppression';

  @override
  String filesDeleteConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Voulez-vous vraiment supprimer $count éléments ?',
      one: 'Voulez-vous vraiment supprimer $count élément ?',
    );
    return '$_temp0';
  }

  @override
  String filesDeleteFailed(String error) {
    return 'Impossible de supprimer les éléments : $error';
  }

  @override
  String filesCopied(String name) {
    return 'Copié : $name';
  }

  @override
  String filesCut(String name) {
    return 'Coupé : $name';
  }

  @override
  String get filesPasted => 'Collé';

  @override
  String get filesPasteIntoItself =>
      'Un dossier ne peut pas être collé dans lui-même.';

  @override
  String get filesAlreadyInFolder => 'L\'élément est déjà dans ce dossier.';

  @override
  String filesPastedAs(String name) {
    return 'Collé sous le nom $name';
  }

  @override
  String get filesMoved => 'Déplacé';

  @override
  String filesPasteFailed(String error) {
    return 'Impossible de coller : $error';
  }

  @override
  String get filesRename => 'Renommer';

  @override
  String get filesNewName => 'Nouveau nom';

  @override
  String get filesNameRequired => 'Entrez un nom';

  @override
  String filesRenameFailed(String error) {
    return 'Impossible de renommer : $error';
  }

  @override
  String get filesOk => 'OK';

  @override
  String filesSizeBytes(String size) {
    return '$size o';
  }

  @override
  String filesSizeKb(String size) {
    return '$size Ko';
  }

  @override
  String filesSizeMb(String size) {
    return '$size Mo';
  }

  @override
  String get filesDirectory => 'Dossier';

  @override
  String get filesFile => 'Fichier';

  @override
  String get filesSize => 'Taille';

  @override
  String get filesModified => 'Modifié le';

  @override
  String get filesPath => 'Chemin';

  @override
  String get filesPaste => 'Coller';

  @override
  String get filesGoHome => 'Dossier de départ';

  @override
  String filesSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sélectionnés',
      one: '$count sélectionné',
    );
    return '$_temp0';
  }

  @override
  String get filesCopy => 'Copier';

  @override
  String get filesMove => 'Déplacer';

  @override
  String get filesEmpty => 'Ce dossier est vide';

  @override
  String get filesDetails => 'Détails';

  @override
  String get debugTitle => 'Débogage';

  @override
  String debugLoadFailed(String error) {
    return 'Impossible de charger les données de débogage : $error';
  }

  @override
  String get debugConnectedToGateway => 'Connecté à la passerelle';

  @override
  String get debugNoModel => 'aucun modèle';

  @override
  String get debugUnknown => 'inconnu';

  @override
  String get debugConnectionDebugger => 'Diagnostic de connexion';

  @override
  String get debugConnectionDebuggerSubtitle =>
      'Tester la connexion à la passerelle Hermes';

  @override
  String get debugTesting => 'Test en cours…';

  @override
  String get debugRunConnectionTest => 'Lancer le test de connexion';

  @override
  String get debugNoTestsYet =>
      'Aucun test lancé. Cliquez sur « Lancer le test de connexion » pour vérifier l\'état de la passerelle Hermes.';

  @override
  String get debugApiInspector => 'Inspecteur d\'API';

  @override
  String get debugApiInspectorSubtitle =>
      'Envoyer des requêtes à n\'importe quel point d\'accès';

  @override
  String get debugMethod => 'Méthode';

  @override
  String get debugUrl => 'URL';

  @override
  String get debugBodyJson => 'Corps (JSON)';

  @override
  String get debugSending => 'Envoi en cours…';

  @override
  String get debugSendRequest => 'Envoyer la requête';

  @override
  String get debugNoRequestsYet => 'Aucune requête envoyée.';

  @override
  String get debugUrlRequired => 'Erreur : l\'URL est obligatoire';

  @override
  String debugSendingMethod(String method) {
    return 'Envoi de la requête $method…';
  }

  @override
  String get debugServiceStatus => 'État des services';

  @override
  String get debugServiceStatusSubtitle => 'Vérifications et diagnostics';

  @override
  String get debugConnectionManager => 'Gestionnaire de connexion';

  @override
  String get debugHermesGateway => 'Passerelle Hermes';

  @override
  String get debugActive => 'Actif';

  @override
  String get debugUnreachable => 'Injoignable';

  @override
  String get debugActiveModel => 'Modèle actif';

  @override
  String get debugNoneSelected => 'Aucun';

  @override
  String debugModelsAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count modèles disponibles',
      one: '$count modèle disponible',
    );
    return '$_temp0';
  }

  @override
  String debugLastError(String error) {
    return 'Dernière erreur : $error';
  }

  @override
  String get debugAuto => 'automatique';

  @override
  String get debugSettings => 'Paramètres de débogage';

  @override
  String get debugExportLogs => 'Exporter les journaux';

  @override
  String get debugExportLogsDescription =>
      'Exporter les journaux d\'application et les diagnostics pour le dépannage';

  @override
  String wizardStepOf(int current, int total) {
    return 'Étape $current sur $total';
  }

  @override
  String get wizardSetUpLater => 'Configurer plus tard';

  @override
  String get wizardComplete => 'Terminer';

  @override
  String get wizardLoading => 'Chargement…';

  @override
  String get wizardNext => 'Suivant';

  @override
  String get wizardCompletionFailed =>
      'La configuration n\'a pas pu être terminée. Réessayez.';

  @override
  String get welcomeStepSubtitle =>
      'Votre compagnon IA local, qui respecte votre vie privée';

  @override
  String get welcomeFeatureChat => 'Discussion';

  @override
  String get welcomeFeatureChatDescription => 'Réponses de l\'IA en direct';

  @override
  String get welcomeFeatureRuntimes => 'Environnements d\'agents';

  @override
  String get welcomeFeatureRuntimesDescription =>
      'Hermes Agent sur cet appareil ou par Tailscale';

  @override
  String get welcomeFeatureDesktopDescription =>
      'Automatisation de l\'interface';

  @override
  String get welcomeFeatureVisionDescription => 'Compréhension de l\'écran';

  @override
  String get welcomeStepInfo =>
      'Nous allons configurer votre IA locale en 2 minutes environ. Le traitement se fait sur la machine qui exécute votre runtime d\'agent : cet ordinateur ou une autre machine de votre choix.';

  @override
  String get locationTitle => 'Où Hermes fonctionne-t-il ?';

  @override
  String get locationSubtitle =>
      'Hermes peut fonctionner sur cet ordinateur ou sur une autre machine que vous joignez par Tailscale, y compris un serveur privé virtuel (VPS).';

  @override
  String get locationThisDevice => 'Cet appareil';

  @override
  String get locationThisDeviceDescription =>
      'Hermes est installé et fonctionne localement';

  @override
  String get locationTailscale => 'Appareil Tailscale ou VPS';

  @override
  String get locationTailscaleDescription =>
      'Hermes sur un serveur à la maison, un VPS ou une autre machine de votre réseau Tailscale';

  @override
  String get tailscaleDiscovering => 'Recherche des appareils Tailscale…';

  @override
  String get tailscaleScanning => 'Analyse de votre réseau Tailscale';

  @override
  String get tailscaleNoDevices => 'Aucun appareil Tailscale trouvé';

  @override
  String get tailscaleNoDevicesHelp =>
      'Vérifiez que Tailscale est installé et connecté.';

  @override
  String get tailscaleChooseOtherMethod =>
      'Choisir une autre méthode de connexion';

  @override
  String get tailscaleSelectServer => 'Choisissez votre serveur Hermes';

  @override
  String tailscaleSelectServerHelp(String port) {
    return 'Choisissez le VPS ou la machine qui exécute Hermes sur votre réseau Tailscale (port $port)';
  }

  @override
  String get tailscaleNoIp => 'Aucune IP';

  @override
  String get tailscaleOnline => 'En ligne';

  @override
  String get urlRemoteSubtitle =>
      'Confirmez l\'URL Tailscale, puis collez la clé API de votre serveur.';

  @override
  String get urlLooking => 'Recherche de Hermes sur cet appareil…';

  @override
  String get urlDetected =>
      'Hermes fonctionne sur cet appareil. Les informations de connexion ci-dessous ont été détectées automatiquement.';

  @override
  String urlEnterLocal(String port) {
    return 'Entrez l\'URL de Hermes Agent pour cet appareil. Le port par défaut est $port.';
  }

  @override
  String get urlConnectRemote => 'Se connecter à un Hermes distant';

  @override
  String get urlConnectLocal => 'Se connecter à Hermes Agent';

  @override
  String get urlLabel => 'URL de Hermes Agent';

  @override
  String get urlAutoDetectingKey => 'Détection automatique de la clé API…';

  @override
  String get urlApiKeyRequired => 'Clé API Hermes (obligatoire)';

  @override
  String get urlApiKey => 'Clé API Hermes';

  @override
  String get urlApiKeyRemoteHint =>
      'Valeur de API_SERVER_KEY sur le serveur distant';

  @override
  String get urlApiKeyLocalHint =>
      'Détectée automatiquement dans la configuration de Hermes';

  @override
  String get urlAutoDiscovered =>
      'Détectée automatiquement dans la configuration de Hermes';

  @override
  String get urlSaveContinue => 'Enregistrer et continuer';

  @override
  String get urlCommandCopied => 'Commande copiée — exécutez-la sur votre VPS';

  @override
  String get urlRemoteHelp =>
      'Sur votre VPS, exécutez cette commande et collez le résultat dans le champ de la clé API ci-dessus.';

  @override
  String get urlCopyCommand => 'Copier la commande';

  @override
  String get connTesting => 'Test de la connexion…';

  @override
  String get connDns => 'Résolution DNS';

  @override
  String get connTcp => 'Connexion TCP';

  @override
  String get connNotTestedYet => 'Connexion pas encore testée';

  @override
  String get connTestAction => 'Tester la connexion';

  @override
  String get connRuntimeApi => 'API de l\'environnement';

  @override
  String get connUnknown => 'Inconnue';

  @override
  String get connFailed => 'Échec de la connexion';

  @override
  String get connRetry => 'Relancer le test';

  @override
  String get connCheckSettings => 'Vérifier les réglages de connexion';

  @override
  String connConnectingTo(String url) {
    return 'Connexion à : $url';
  }

  @override
  String get connSuccess => 'Connexion réussie !';

  @override
  String get connConnectedTo => 'Connecté à :';

  @override
  String get completionAllSet => 'Presque terminé';

  @override
  String get completionConfigured =>
      'Vérifiez votre configuration, puis sélectionnez Terminer pour l\'enregistrer.';

  @override
  String get completionSaving => 'Enregistrement de la configuration…';

  @override
  String get completionConfiguration => 'Configuration :';

  @override
  String get completionRuntime => 'Environnement';

  @override
  String get completionLocation => 'Emplacement';

  @override
  String get completionLocal => 'Local';

  @override
  String get completionRemote => 'Distant';

  @override
  String get completionReady => 'Ensuite : commencez à discuter';

  @override
  String get completionDone =>
      'Après avoir sélectionné Terminer, la discussion s\'ouvre.';

  @override
  String get installStatusInstalled => 'Installé';

  @override
  String get installStatusSkipped => 'Ignoré';

  @override
  String get installStatusFailed => 'Échec';

  @override
  String get providerCustom => 'Personnalisé';

  @override
  String get botInstallComplete =>
      'Installation terminée. Toutes les étapes ont réussi ou ont été ignorées.';

  @override
  String botInstallFailed(String steps) {
    return 'Échec de l\'installation : $steps';
  }

  @override
  String get eventsTitle => 'Flux d\'événements';

  @override
  String get eventsRunFinished => 'Exécution terminée';

  @override
  String get eventsNoRuntime => 'Aucun environnement d\'agent connecté';

  @override
  String get eventsConnectHelp =>
      'Connectez un environnement Hermes pour voir les événements en direct.';

  @override
  String get eventsResume => 'Reprendre';

  @override
  String get eventsPause => 'Pause';

  @override
  String get eventsWaiting => 'En attente d\'événements de l\'agent…';

  @override
  String get guiTitle => 'Automatisation de l\'interface';

  @override
  String get guiActionsUnavailable =>
      'Le contrôle de l\'interface est désactivé pour cet environnement. C\'est le plugin de l\'environnement qui le fait, et celui-ci n\'en a pas.';

  @override
  String guiLocalRuntime(String product) {
    return 'L\'outil computer-use de Hermes est bloqué. Le contrôle du bureau passe par le plugin $product, et vous approuvez chaque action dans cette application. Ces commandes ne sont pas encore disponibles. Cette application ne capture pas l\'écran et ne l\'envoie nulle part.';
  }

  @override
  String get guiHarnessConsent =>
      'Autoriser le plugin de l\'environnement à utiliser ses autres outils de capture d\'écran';

  @override
  String get guiHarnessAllowed =>
      'Autorisé pour les autres outils de capture d\'écran seulement. L\'outil computer-use de Hermes reste bloqué. Cette application ne capture pas l\'écran.';

  @override
  String get guiAuditUnavailable =>
      'Le contrôle de l\'interface reste désactivé, car le journal d\'audit n\'a pas pu être écrit.';

  @override
  String get guiStateUnavailable =>
      'Le contrôle de l\'écran reste désactivé. Cette application ne peut pas joindre le dossier Hermes où le plugin lit ce réglage.';

  @override
  String get guiStateWriteFailed =>
      'Le réglage n\'a pas pu être enregistré, le contrôle de l\'écran reste donc tel quel.';

  @override
  String get adminUsersTitle => 'Gestion des utilisateurs';

  @override
  String get adminUsersSubtitle =>
      'Consulter et gérer les comptes, les abonnements et les autorisations des utilisateurs';

  @override
  String get adminUsersSearchHint =>
      'Rechercher par courriel, nom d\'utilisateur ou identifiant…';

  @override
  String get adminUsersTierFilter => 'Forfait';

  @override
  String get adminUsersAllTiers => 'Tous les forfaits';

  @override
  String get adminUsersStatusFilter => 'État du compte';

  @override
  String get adminUsersAllStatuses => 'Tous les états';

  @override
  String get adminStatusActive => 'Actif';

  @override
  String get adminStatusSuspended => 'Suspendu';

  @override
  String get adminStatusDeleted => 'Supprimé';

  @override
  String get adminUsersSortBy => 'Trier par';

  @override
  String get adminUsersSortRegistration => 'Date d\'inscription';

  @override
  String get adminUsersLastLogin => 'Dernière connexion';

  @override
  String get adminEmail => 'Courriel';

  @override
  String get adminUsersAscending => 'Croissant';

  @override
  String get adminUsersDescending => 'Décroissant';

  @override
  String get adminUsersNoPermissionView =>
      'Vous n\'avez pas l\'autorisation de consulter les utilisateurs';

  @override
  String adminUsersLoadFailed(String error) {
    return 'Impossible de charger les utilisateurs : $error';
  }

  @override
  String get adminUsersNone => 'Aucun utilisateur trouvé';

  @override
  String get adminUsername => 'Nom d\'utilisateur';

  @override
  String get adminSubscription => 'Abonnement';

  @override
  String get adminRegistered => 'Inscrit le';

  @override
  String get adminNotAvailable => 'S. O.';

  @override
  String get adminViewDetails => 'Voir les détails';

  @override
  String get adminSuspend => 'Suspendre';

  @override
  String get adminReactivate => 'Réactiver';

  @override
  String adminUsersShowing(int from, int to, int total) {
    return 'Utilisateurs $from à $to sur $total';
  }

  @override
  String adminPageOf(int page, int total) {
    return 'Page $page sur $total';
  }

  @override
  String adminUserDetailsLoadFailed(String error) {
    return 'Impossible de charger les détails de l\'utilisateur : $error';
  }

  @override
  String get adminUserDetails => 'Détails de l\'utilisateur';

  @override
  String get adminNoUserDetails => 'Aucun détail disponible';

  @override
  String get adminProfileInfo => 'Profil';

  @override
  String get adminUserId => 'Identifiant de l\'utilisateur';

  @override
  String get adminSubscriptionInfo => 'Abonnement';

  @override
  String get adminTier => 'Forfait';

  @override
  String get adminPeriodStart => 'Début de la période en cours';

  @override
  String get adminPeriodEnd => 'Fin de la période en cours';

  @override
  String get adminCancellation => 'Annulation';

  @override
  String get adminCancelAtPeriodEnd => 'Prévue à la fin de la période';

  @override
  String get adminRecentPayments => 'Paiements récents';

  @override
  String get adminActiveSessions => 'Sessions actives';

  @override
  String get adminRecentActivity => 'Activité récente';

  @override
  String get adminDate => 'Date';

  @override
  String get adminAmount => 'Montant';

  @override
  String get adminMethod => 'Méthode';

  @override
  String get adminIpAddress => 'Adresse IP';

  @override
  String get adminUserAgent => 'Navigateur (User-Agent)';

  @override
  String get adminLastActive => 'Dernière activité';

  @override
  String get adminUnknownAction => 'Action inconnue';

  @override
  String get adminInvalidDate => 'Date invalide';

  @override
  String get adminNoPermissionEdit =>
      'Vous n\'avez pas l\'autorisation de modifier les utilisateurs';

  @override
  String get adminSubscriptionUpdated =>
      'Abonnement de l\'utilisateur mis à jour';

  @override
  String adminUpdateFailed(String error) {
    return 'Impossible de mettre à jour l\'utilisateur : $error';
  }

  @override
  String get adminEditSubscriptionTitle =>
      'Modifier l\'abonnement de l\'utilisateur';

  @override
  String adminUserLabel(String email) {
    return 'Utilisateur : $email';
  }

  @override
  String get adminSuspendReasonMissing => 'Indiquez la raison de la suspension';

  @override
  String get adminNoPermissionSuspend =>
      'Vous n\'avez pas l\'autorisation de suspendre des utilisateurs';

  @override
  String get adminSuspended => 'Utilisateur suspendu';

  @override
  String adminSuspendFailed(String error) {
    return 'Impossible de suspendre l\'utilisateur : $error';
  }

  @override
  String get adminSuspendTitle => 'Suspendre le compte';

  @override
  String get adminSuspendWarning =>
      'Le compte sera suspendu et l\'utilisateur ne pourra plus accéder à l\'application.';

  @override
  String get adminSuspendReason => 'Raison de la suspension *';

  @override
  String get adminSuspendReasonHint =>
      'Indiquez pourquoi ce compte est suspendu';

  @override
  String get adminNoPermissionReactivate =>
      'Vous n\'avez pas l\'autorisation de réactiver des utilisateurs';

  @override
  String get adminReactivated => 'Utilisateur réactivé';

  @override
  String adminReactivateFailed(String error) {
    return 'Impossible de réactiver l\'utilisateur : $error';
  }

  @override
  String get adminReactivateTitle => 'Réactiver le compte';

  @override
  String get adminReactivateInfo =>
      'Le compte sera réactivé et l\'utilisateur retrouvera l\'accès à l\'application.';

  @override
  String get adminDashboardTitle => 'Tableau de bord';

  @override
  String get adminRefreshMetrics => 'Actualiser les indicateurs';

  @override
  String get adminTotalUsers => 'Utilisateurs au total';

  @override
  String adminNewThisMonth(String count) {
    return '$count nouveaux ce mois-ci';
  }

  @override
  String get adminActiveUsers => 'Utilisateurs actifs';

  @override
  String adminPercentOfTotal(String percent) {
    return '$percent % du total';
  }

  @override
  String get adminMrr => 'Revenu mensuel récurrent';

  @override
  String adminFromSubscribers(String count) {
    return 'Provenant de $count abonnés';
  }

  @override
  String get adminCurrentMonthRevenue => 'Revenu du mois en cours';

  @override
  String adminTransactionsCount(String count) {
    return '$count transactions';
  }

  @override
  String get adminSubscriptionDistribution => 'Répartition des abonnements';

  @override
  String adminConversionRate(String rate) {
    return 'Taux de conversion : $rate %';
  }

  @override
  String get adminTierFree => 'Gratuit';

  @override
  String get adminTierPremium => 'Premium';

  @override
  String get adminTierEnterprise => 'Entreprise';

  @override
  String adminCountPercent(int count, String percent) {
    return '$count ($percent %)';
  }

  @override
  String get adminNoRecentTransactions => 'Aucune transaction récente';

  @override
  String get adminRecentTransactions => 'Transactions récentes';

  @override
  String adminToday(String time) {
    return 'Aujourd\'hui $time';
  }

  @override
  String get adminYesterday => 'Hier';

  @override
  String adminDaysAgo(int days) {
    return 'il y a $days jours';
  }

  @override
  String auditLoadDetailsFailed(String error) {
    return 'Impossible de charger les détails de l\'entrée : $error';
  }

  @override
  String get auditExported => 'Journal d\'audit exporté';

  @override
  String auditExportFailed(String error) {
    return 'Impossible d\'exporter le journal : $error';
  }

  @override
  String get auditTitle => 'Journal d\'audit';

  @override
  String get auditFilters => 'Filtres';

  @override
  String get auditExportCsv => 'Exporter en CSV';

  @override
  String auditFilterAdmin(String value) {
    return 'Administrateur : $value';
  }

  @override
  String auditFilterAction(String value) {
    return 'Action : $value';
  }

  @override
  String auditFilterResource(String value) {
    return 'Ressource : $value';
  }

  @override
  String auditFilterAffectedUser(String value) {
    return 'Utilisateur visé : $value';
  }

  @override
  String auditFilterFrom(String date) {
    return 'Du : $date';
  }

  @override
  String auditFilterTo(String date) {
    return 'Au : $date';
  }

  @override
  String auditFilterSeverity(String value) {
    return 'Gravité : $value';
  }

  @override
  String get auditTimestamp => 'Horodatage';

  @override
  String get auditAction => 'Action';

  @override
  String get auditResource => 'Ressource';

  @override
  String get auditAdmin => 'Administrateur';

  @override
  String get auditAffectedUser => 'Utilisateur visé';

  @override
  String get auditSeverity => 'Gravité';

  @override
  String auditShowing(int from, int to, int total) {
    return 'Entrées $from à $to sur $total';
  }

  @override
  String auditError(String error) {
    return 'Erreur : $error';
  }

  @override
  String get auditNone => 'Aucune entrée trouvée dans le journal';

  @override
  String get auditClearFilters => 'Effacer les filtres';

  @override
  String get auditFilterTitle => 'Filtrer le journal d\'audit';

  @override
  String get auditAdminUserId => 'Identifiant de l\'administrateur';

  @override
  String get auditAdminUserIdHint =>
      'Filtrer par identifiant d\'administrateur';

  @override
  String get auditActionHint => 'ex. : user_suspended, refund_processed';

  @override
  String get auditResourceType => 'Type de ressource';

  @override
  String get auditResourceTypeHint => 'ex. : user, subscription, transaction';

  @override
  String get auditAffectedUserId => 'Identifiant de l\'utilisateur visé';

  @override
  String get auditAffectedUserIdHint =>
      'Filtrer par identifiant de l\'utilisateur visé';

  @override
  String get auditDateRange => 'Période';

  @override
  String get auditStartDate => 'Date de début';

  @override
  String get auditEndDate => 'Date de fin';

  @override
  String get auditAllSeverities => 'Toutes les gravités';

  @override
  String get auditClearAll => 'Tout effacer';

  @override
  String get auditDetailsTitle => 'Détails de l\'entrée';

  @override
  String get auditLogId => 'Identifiant de l\'entrée';

  @override
  String get auditResourceId => 'Identifiant de la ressource';

  @override
  String get auditAdminUser => 'Administrateur';

  @override
  String get auditRole => 'Rôle';

  @override
  String get auditActionDetails => 'Détails de l\'action';

  @override
  String adminsLoadFailed(String error) {
    return 'Impossible de charger les administrateurs : $error';
  }

  @override
  String get adminsRevokeTitle => 'Retirer le rôle d\'administrateur';

  @override
  String adminsRevokeConfirm(String role, String email) {
    return 'Voulez-vous vraiment retirer le rôle $role à $email ?';
  }

  @override
  String get adminsRevoke => 'Retirer';

  @override
  String get adminsRevoked => 'Rôle d\'administrateur retiré';

  @override
  String adminsRevokeFailed(String error) {
    return 'Impossible de retirer le rôle : $error';
  }

  @override
  String get adminsRoleSuper => 'Super administrateur';

  @override
  String get adminsRoleSupport => 'Administrateur du soutien';

  @override
  String get adminsRoleFinance => 'Administrateur des finances';

  @override
  String get adminsSuperRequired => 'Accès super administrateur requis';

  @override
  String get adminsSuperRequiredBody =>
      'Seuls les super administrateurs peuvent gérer les comptes d\'administrateur.';

  @override
  String get adminsTitle => 'Gestion des administrateurs';

  @override
  String get adminsSubtitle =>
      'Gérer les comptes et les rôles d\'administrateur';

  @override
  String get adminsAdd => 'Ajouter un administrateur';

  @override
  String get adminsNone => 'Aucun administrateur trouvé';

  @override
  String get adminsTotalActions => 'Actions au total';

  @override
  String get adminsRecent30d => 'Récentes (30 j)';

  @override
  String get adminsLastAction => 'Dernière action';

  @override
  String get adminsToday => 'Aujourd\'hui';

  @override
  String adminsWeeksAgo(int weeks) {
    return 'il y a $weeks sem.';
  }

  @override
  String adminsMonthsAgo(int months) {
    return 'il y a $months mois';
  }

  @override
  String get adminsUnknown => 'Inconnue';

  @override
  String get adminsAssigned => 'Rôle d\'administrateur attribué';

  @override
  String get adminsAddTitle => 'Ajouter un administrateur';

  @override
  String get adminsEmailAddress => 'Adresse courriel';

  @override
  String get adminsEmailRequired => 'Le courriel est obligatoire';

  @override
  String get adminsEmailInvalid => 'Adresse courriel invalide';

  @override
  String get adminsSelectRole => 'Choisir un rôle';

  @override
  String get adminsSupportDescription => 'Gestion des utilisateurs et soutien';

  @override
  String get adminsFinanceDescription =>
      'Paiements, remboursements et rapports';

  @override
  String get commonCopyMessage => 'Copier le message';

  @override
  String get crashReportingTitle => 'Envoyer les rapports de plantage';

  @override
  String get cloudLlmProvidersTitle => 'Autoriser les fournisseurs LLM cloud';

  @override
  String get microsoftSpeechTitle =>
      'Autoriser la synthèse vocale Microsoft en ligne';

  @override
  String get navExpandSidebar => 'Déplier la barre latérale';

  @override
  String get navCollapseSidebar => 'Replier la barre latérale';

  @override
  String get agentStatusTitle => 'État de l\'agent';

  @override
  String get agentStatusBackToChat => 'Retour au chat';

  @override
  String get constructionBackToApp => 'Retour à l\'application';

  @override
  String get voiceActionTest => 'Tester';

  @override
  String get voiceActionListen => 'Écouter';

  @override
  String get voiceActionResetVoice => 'Réinitialiser la voix';

  @override
  String get voiceStatusListening => 'À l\'écoute';

  @override
  String get voiceStatusWake => 'Réveil';

  @override
  String get voiceStatusUserLine => 'Ligne utilisateur';

  @override
  String get voiceStatusAssistantReply => 'Réponse de l\'assistant';

  @override
  String get voiceStatusDoneSpeaking => 'Fin de la parole';

  @override
  String get approvalTitle => 'Approbation requise';

  @override
  String get approvalSubtitle =>
      'Vérifiez ce que l\'agent veut faire avant qu\'il s\'exécute.';

  @override
  String get approvalApprove => 'Approuver';

  @override
  String get approvalDeny => 'Refuser';

  @override
  String get approvalDetailsHeading => 'Détails';

  @override
  String approvalWorkflow(String workflowId) {
    return 'Flux : $workflowId';
  }

  @override
  String get approvalCategoryDataExport => 'Export de données';

  @override
  String get approvalCategoryIntegrationCall => 'Appel d\'intégration';

  @override
  String get approvalCategoryCustom => 'Action critique';

  @override
  String get approvalCategoryShell => 'Exécuter une commande';

  @override
  String get approvalCategoryFileWrite =>
      'Écrire un fichier hors de l\'espace de travail';

  @override
  String get approvalCategoryEmailSend => 'Envoyer un courriel ou un message';

  @override
  String get approvalCategoryPayment => 'Effectuer un paiement';

  @override
  String get approvalCategoryDeletion => 'Supprimer quelque chose';

  @override
  String get approvalCategoryDesktopInput => 'Contrôler le bureau';

  @override
  String desktopInputApprovalHeading(String requester) {
    return '$requester veut faire ceci sur votre bureau';
  }

  @override
  String get desktopInputApp => 'Application';

  @override
  String get desktopInputWindow => 'Fenêtre';

  @override
  String get desktopInputAction => 'Action';

  @override
  String get desktopInputTarget => 'Élément';

  @override
  String get desktopInputText =>
      'Texte à saisir (exactement tel qu\'il sera saisi)';

  @override
  String get desktopInputKeys => 'Combinaison de touches';

  @override
  String get desktopInputNotReported => '(non indiqué)';

  @override
  String get desktopInputKindClick => 'Cliquer';

  @override
  String get desktopInputKindTypeText => 'Saisir du texte';

  @override
  String get desktopInputKindKeyChord => 'Appuyer sur des touches';

  @override
  String get desktopInputKindScroll => 'Défiler';

  @override
  String desktopInputTargetValue(String role, String name) {
    return '$role : $name';
  }

  @override
  String get desktopInputOnceNotice =>
      'Approuver autorise cette seule action. La suivante redemandera.';

  @override
  String approvalToolLine(String tool) {
    return 'Outil : $tool';
  }

  @override
  String get approvalPausedNotice =>
      'L\'agent est en pause jusqu\'à votre décision. Approuver ne permet que cette action.';

  @override
  String get approvalApproveOnce => 'Approuver une fois';

  @override
  String approvalNoticeTimedOut(String tool) {
    return 'Personne n\'a répondu à temps : $tool a été refusé et ne s\'est pas exécuté.';
  }

  @override
  String approvalNoticeNotDescribed(String tool) {
    return '$tool a été refusé sans vous demander, car l\'application ne pouvait pas montrer ce qu\'il ferait. Il ne s\'est pas exécuté.';
  }

  @override
  String approvalNoticeRunEnded(String tool) {
    return 'La demande pour $tool s\'est terminée avant votre décision : elle a été refusée et ne s\'est pas exécutée.';
  }

  @override
  String get approvalPendingBanner => 'Approbation en attente';

  @override
  String get approvalDesktopActions =>
      'Les actions du bureau nécessitent une approbation';

  @override
  String get approvalDeniedSnack => 'Action refusée';

  @override
  String approvalExportSettingsSummary(String filename) {
    return 'Exporter tous les réglages de l\'application vers $filename.';
  }

  @override
  String get approvalExportAuditSummary =>
      'Télécharger les journaux d\'audit administrateur en CSV.';

  @override
  String approvalRevokeDeviceSummary(String deviceId) {
    return 'Révoquer l\'accès du connecteur cloud pour l\'appareil $deviceId.';
  }

  @override
  String get chatHistoryNotSaved =>
      'L\'historique du chat n\'est pas enregistré sur cet appareil. Vérifiez que le trousseau du système est disponible, puis redémarrez l\'application.';

  @override
  String get chatStopReply => 'Arrêter';

  @override
  String get chatStopShowingReply => 'Arrêter l\'affichage de la réponse';

  @override
  String get chatReplyStopped => 'Arrêtée';

  @override
  String get chatThinking => 'Réflexion…';

  @override
  String toolCallsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appels d\'outils',
      one: '1 appel d\'outil',
    );
    return '$_temp0';
  }

  @override
  String toolCallsRunning(String tool) {
    return 'Exécution de $tool…';
  }

  @override
  String toolCallsFailures(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '($count échecs)',
      one: '(1 échec)',
    );
    return '$_temp0';
  }

  @override
  String get sessionsTabAgents => 'Sessions d\'agent';

  @override
  String get sessionsTabScheduled => 'Planifiées';

  @override
  String get sessionsPreview => 'Dernier message';

  @override
  String get sessionsLastActive => 'Dernière activité';

  @override
  String get agentsRegistrySignInRequired =>
      'Connectez-vous pour voir les agents enregistrés.';

  @override
  String get authCallbackRejected =>
      'La connexion n\'a pas abouti : le lien de connexion est invalide, expiré ou n\'a pas été lancé depuis l\'application. Relancez la connexion depuis l\'application.';

  @override
  String get authCallbackDifferentAccount =>
      'Ce lien de connexion correspond à un autre compte. Votre session actuelle a été conservée. Déconnectez-vous, puis relancez la connexion depuis l\'application pour changer de compte.';

  @override
  String get agentsRegistryForbidden =>
      'Votre compte n\'est pas autorisé à voir le registre des agents.';

  @override
  String agentsRegistryLoadFailed(String error) {
    return 'Impossible de charger le registre des agents : $error';
  }

  @override
  String get adminDnsDeleteConfirmTitle => 'Supprimer l\'enregistrement DNS ?';

  @override
  String adminDnsDeleteConfirmBody(String recordType, String recordName) {
    return 'Cette action retire l\'enregistrement $recordType « $recordName » de la zone DNS en production. La distribution ou l\'authentification des courriels qui en dépend peut cesser de fonctionner.';
  }

  @override
  String get adminDnsDeleteConfirmAction => 'Supprimer l\'enregistrement';

  @override
  String get adminDnsValidationPassed =>
      'Tous les enregistrements DNS ont passé la validation';

  @override
  String get adminDnsValidationFailed =>
      'Certains enregistrements DNS n\'ont pas passé la validation :';

  @override
  String adminDnsValidationErrorLine(String recordType, String message) {
    return '$recordType : $message';
  }

  @override
  String get adminDnsValidationNoDetails =>
      'Aucun détail n\'a été fourni pour cet enregistrement.';

  @override
  String get adminEmailSaveNotAvailable =>
      'L\'enregistrement des paramètres du fournisseur de courriel n\'est pas encore disponible : le serveur n\'accepte pas cette configuration depuis l\'application. Rien dans ce formulaire n\'est enregistré.';

  @override
  String get adminEmailSaveNotAvailableButton =>
      'Enregistrer (pas encore disponible)';

  @override
  String get cloudServicesTitle => 'Services infonuagiques';

  @override
  String cloudServicesSubtitleDefault(String product) {
    return 'Désactivé par défaut. Tant que c\'est désactivé, rien n\'est envoyé au service infonuagique $product.';
  }

  @override
  String cloudServicesSubtitleOnRegistered(String product) {
    return 'Activé. Cet appareil est inscrit auprès du service infonuagique $product. La synchronisation du cerveau et l\'historique des conversations l\'utilisent dès leur prochaine synchronisation.';
  }

  @override
  String cloudServicesSubtitleOnPending(String product) {
    return 'Activé. La synchronisation du cerveau et l\'historique des conversations utilisent le service infonuagique $product dès leur prochaine synchronisation. L\'inscription de l\'appareil n\'est pas terminée; l\'application réessaie au prochain démarrage.';
  }

  @override
  String cloudServicesSubtitleOff(String product) {
    return 'Désactivé. Plus rien n\'est envoyé au service infonuagique $product. Les données déjà envoyées restent sur le serveur : désactiver ce réglage ne les supprime pas.';
  }

  @override
  String get cloudServicesSaveFailed =>
      'Impossible d\'enregistrer ce réglage. Rien n\'a été modifié.';

  @override
  String get cloudServicesDialogTitle => 'Activer les services infonuagiques?';

  @override
  String cloudServicesDialogIntro(String product) {
    return 'Tant que c\'est activé, l\'application envoie ce qui suit au service infonuagique $product :';
  }

  @override
  String get cloudServicesDialogDeviceRegistration =>
      'Inscription de l\'appareil et signal de présence toutes les 2 minutes : identifiant, nom, plateforme et version de l\'application de cet appareil.';

  @override
  String get cloudServicesDialogBrainSync =>
      'Synchronisation du cerveau toutes les 5 minutes : les événements d\'activité des agents et les modifications d\'enregistrements en attente stockés sur cet appareil sont envoyés, et les événements récents sont téléchargés.';

  @override
  String get cloudServicesDialogChatHistory =>
      'Historique des conversations, lorsque vous êtes connecté : vos conversations et leurs messages sont envoyés, et les conversations enregistrées sur le serveur sont téléchargées.';

  @override
  String get cloudServicesDialogWebNote =>
      'Dans l\'application Web, l\'historique des conversations n\'est envoyé que lorsque ce réglage est activé. S\'il est désactivé, la session en cours reste en mémoire et n\'est pas enregistrée dans le navigateur ni sur le serveur.';

  @override
  String get wizardCloudServicesQuietNote =>
      'Les Services infonuagiques sont désactivés. Vous pourrez les activer plus tard dans les réglages.';

  @override
  String get cloudServicesDialogOutro =>
      'Vous pouvez désactiver ce réglage en tout temps. Le désactiver arrête les nouveaux envois; cela ne supprime pas les données déjà envoyées.';

  @override
  String get cloudServicesDialogCancel => 'Annuler';

  @override
  String get cloudServicesDialogConfirm => 'Activer';

  @override
  String get localModelCheckChecking =>
      'Vérification de la capacité de cet ordinateur à héberger un modèle local...';

  @override
  String get appRuntimeCheckSupportedTitle =>
      'L\'application peut fonctionner sur cet ordinateur';

  @override
  String get appRuntimeCheckSupportedBody =>
      'Aucun minimum matériel n\'est encore défini pour l\'application elle-même : un ordinateur de bureau ou portable ordinaire est donc indiqué comme pris en charge, sauf si la détection échoue. Ceci est distinct de la vérification du modèle local ci-dessous.';

  @override
  String get appRuntimeCheckUnknownTitle =>
      'Impossible de vérifier si l\'application peut fonctionner ici';

  @override
  String get appRuntimeCheckUnknownBody =>
      'La détection du matériel n\'a pas donné de résultat. Cela ne veut pas dire que l\'application ne peut pas fonctionner sur cet ordinateur : aucun minimum matériel n\'est encore défini pour l\'application elle-même.';

  @override
  String get localModelCheckSectionLabel =>
      'Modèle local (distinct du fonctionnement de l\'application)';

  @override
  String get localModelGpuNote =>
      'Seules les preuves du harness comptent : modèles Hermes chargés ou entrée catalogue qui tient entièrement sur le GPU (pas de débordement en mémoire système), ou un serveur Ollama, LM Studio ou llama.cpp joignable avec un modèle déjà chargé. La mémoire système seule et l\'inférence CPU seule ne comptent pas.';

  @override
  String get localModelCheckSufficientTitle =>
      'Cet ordinateur peut héberger un modèle local';

  @override
  String get localModelCheckSufficientBody =>
      'Votre runtime d\'agent et son modèle local peuvent fonctionner ici.';

  @override
  String get localModelCheckInsufficientTitle =>
      'Cet ordinateur n\'a peut-être pas le matériel nécessaire pour un modèle local';

  @override
  String get localModelCheckInsufficientBody =>
      'Vous pouvez quand même utiliser l\'application ici : le modèle peut fonctionner sur une machine locale que nous fournissons, ou sur un autre ordinateur de votre choix.';

  @override
  String get localModelCheckUnknownTitle =>
      'Vérification du modèle local non disponible';

  @override
  String get localModelCheckUnknownBody =>
      'Un modèle local demande une preuve du harness : un modèle Hermes chargé ou une entrée catalogue adaptée au GPU, ou un modèle chargé dans Ollama, LM Studio ou llama.cpp. Si cet ordinateur n\'a rien de cela, le modèle peut fonctionner sur une machine locale que nous fournissons.';

  @override
  String get localModelReasonUnsupportedPlatform =>
      'La détection du harness n\'est pas disponible sur cette plateforme.';

  @override
  String localModelReasonNoHarness(String memoryGb) {
    return 'Non prouvé : aucun harness de modèle local détecté. La mémoire système ($memoryGb Go) seule ne compte pas.';
  }

  @override
  String get localModelReasonHarnessEvidenceUnavailable =>
      'Non prouvé : un harness local a été trouvé, mais il n\'a fourni aucune preuve de modèle chargé ou d\'adéquation.';

  @override
  String get localModelReasonHermesLoadedModel =>
      'Qualifié par Hermes : au moins un modèle local géré est chargé.';

  @override
  String get localModelReasonHermesCatalogGpuFit =>
      'Qualifié par Hermes : le catalogue indique une version qui tient entièrement sur le GPU de cette machine.';

  @override
  String get localModelReasonHermesCatalogSpillOnly =>
      'Non prouvé : les versions du catalogue Hermes pour cette machine débordent en mémoire système, ce qui ne compte pas comme capacité de modèle local.';

  @override
  String get localModelReasonHermesCatalogNoFit =>
      'Non prouvé : le catalogue Hermes n\'indique aucune version adaptée à cette machine.';

  @override
  String get localModelArchitectureUnknown => 'architecture non détectée';

  @override
  String localModelReasonLoadedModel(String providers) {
    return 'Qualifié grâce à un modèle chargé : $providers fonctionne avec au moins un modèle chargé.';
  }

  @override
  String localModelReasonProviderNoModel(String providers, String memoryGb) {
    return 'Non prouvé : $providers fonctionne mais n\'indique aucun modèle chargé. La mémoire système ($memoryGb Go) seule ne compte pas.';
  }

  @override
  String get downloadLocalModelRequirement =>
      'Pour exécuter un modèle local sur le même ordinateur, il faut une preuve du harness : un modèle Hermes chargé ou une entrée catalogue adaptée au GPU, ou un modèle chargé dans Ollama, LM Studio ou llama.cpp. Sans cela, l\'application peut utiliser une machine locale que nous fournissons pour exécuter le modèle.';

  @override
  String get connectorsTitle => 'Connecteurs';

  @override
  String get connectorsNav => 'Connecteurs';

  @override
  String get connectorsSearchHint => 'Rechercher des connecteurs';

  @override
  String connectorsFilterAll(int count) {
    return 'Tous ($count)';
  }

  @override
  String connectorsFilterConnected(int count) {
    return 'Connectés ($count)';
  }

  @override
  String connectorsFilterAvailable(int count) {
    return 'Disponibles ($count)';
  }

  @override
  String get connectorsCategoryAll => 'Toutes les catégories';

  @override
  String get connectorsCategoryProductivity => 'Productivité';

  @override
  String get connectorsCategoryEmail => 'Courriel';

  @override
  String get connectorsSectionConnected => 'Connectés';

  @override
  String get connectorsSectionAvailable => 'Disponibles';

  @override
  String get connectorsEmptyConnected => 'Aucun compte connecté';

  @override
  String get connectorsEmptyAvailable => 'Aucun connecteur ne correspond';

  @override
  String get connectorsConnectedBadge => 'Connecté';

  @override
  String get connectorsAddTooltip => 'Voir le connecteur';

  @override
  String get connectorsScopedTools => 'Outils autorisés';

  @override
  String get connectorsNoTools => 'Aucun outil n\'est accordé';

  @override
  String get connectorsToolsNotGranted =>
      'Ces outils ne sont pas accordés tant qu\'un compte n\'est pas connecté.';

  @override
  String get connectorsAlias => 'Alias du compte';

  @override
  String get connectorsLastSync => 'Dernière synchronisation réussie';

  @override
  String get connectorsLastSyncNever => 'Aucune synchronisation réussie';

  @override
  String get connectorsAliasEmpty => 'Aucun alias';

  @override
  String get connectorsHealth => 'Santé';

  @override
  String get connectorsHealthHealthy => 'Sain';

  @override
  String get connectorsHealthDegraded => 'Dégradé';

  @override
  String get connectorsHealthUnknown => 'Inconnu';

  @override
  String get connectorsRevoke => 'Révoquer';

  @override
  String get connectorsReconnect => 'Reconnecter';

  @override
  String get connectorsActionNotAvailable => 'Pas encore disponible';

  @override
  String get connectorsReadOnlyNote => 'Lecture seule. Rien n\'est envoyé.';

  @override
  String get emailTriageTitle => 'Tri des courriels';

  @override
  String emailTriageIntro(String product) {
    return 'Classez, sur demande, les derniers messages de votre boîte courriel connectée en urgent, courant ou pourriel. $product ne fait que les lire : votre boîte n\'est pas modifiée et rien n\'est envoyé. Les messages sont classés sur cet ordinateur et les résultats y restent.';
  }

  @override
  String get emailTriageRunButton => 'Trier la boîte maintenant';

  @override
  String get emailTriageRunning => 'Tri en cours...';

  @override
  String get emailTriageReasonDesktopOnly =>
      'Le tri n\'est offert que dans l\'application de bureau.';

  @override
  String get emailTriageReasonNotConnected =>
      'Connectez une boîte courriel IMAP ci-dessus pour la trier.';

  @override
  String get emailTriageReasonNoReadAccess =>
      'Cette boîte courriel n\'est pas autorisée à être lue pour le moment. Déconnectez-la, puis connectez-la de nouveau.';

  @override
  String emailTriageDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages triés.',
      one: '1 message trié.',
      zero: 'Aucun message trouvé dans la boîte courriel.',
    );
    return '$_temp0';
  }

  @override
  String emailTriageStopped(int count) {
    return 'Le tri s\'est arrêté parce que la boîte courriel a été déconnectée ou ne peut plus être lue. Messages triés avant l\'arrêt : $count.';
  }

  @override
  String get emailTriageAuditFailed =>
      'Le tri s\'est arrêté parce qu\'une décision n\'a pas pu être consignée dans le journal d\'audit de cet appareil.';

  @override
  String get emailTriageListFailed =>
      'Le tri n\'a pas pu lire la boîte courriel. Vérifiez la connexion et réessayez.';

  @override
  String get emailTriageCategoryUrgent => 'Urgent';

  @override
  String get emailTriageCategoryRoutine => 'Courant';

  @override
  String get emailTriageCategorySpam => 'Pourriel';

  @override
  String get emailTriageSourceRules => 'règles par mots-clés';

  @override
  String get emailTriageSourceModel => 'modèle local';

  @override
  String emailTriageDecidedBy(String source) {
    return 'Décidé par : $source';
  }

  @override
  String get emailTriageNoSubject => '(sans objet)';

  @override
  String get emailTriageLocalNote =>
      'Ces résultats et les brouillons restent sur cet appareil et sont perdus à la fermeture de l\'application. Le journal d\'audit ne garde que la catégorie, la méthode de décision et une référence, jamais l\'objet, l\'expéditeur ni le texte.';

  @override
  String get emailTriageDraftButton => 'Créer un brouillon de réponse';

  @override
  String get emailTriageDraftsOff =>
      'Les brouillons sont désactivés pour cette boîte courriel : aucun brouillon de réponse ne peut être créé. Activez les brouillons dans les réglages de la boîte courriel ci-dessus.';

  @override
  String get emailTriageNoReplyAddress =>
      'Ce message n\'a pas d\'adresse de réponse : aucun brouillon ne peut être créé.';

  @override
  String get emailTriageDraftTitle => 'Brouillon de réponse';

  @override
  String emailTriageDraftTo(String to) {
    return 'À : $to';
  }

  @override
  String emailTriageDraftSubject(String subject) {
    return 'Objet : $subject';
  }

  @override
  String get emailTriageDraftBodyLabel => 'Votre réponse';

  @override
  String emailTriageDraftNotSent(String product) {
    return 'Le brouillon reste dans $product. Il n\'est pas envoyé ni enregistré dans votre boîte courriel. C\'est vous qui l\'envoyez.';
  }

  @override
  String get emailTriageDraftSave => 'Enregistrer le brouillon';

  @override
  String get emailTriageDraftCancel => 'Annuler';

  @override
  String get emailTriageDraftSaved =>
      'Brouillon enregistré dans l\'application. Rien n\'a été envoyé.';

  @override
  String get emailTriageDraftInApp =>
      'Brouillon enregistré dans l\'application (non envoyé).';

  @override
  String get emailTriageDraftFailed =>
      'Le brouillon n\'a pas pu être enregistré.';

  @override
  String get accountDeletionTitle => 'Supprimer mon compte';

  @override
  String accountDeletionSubtitle(String product) {
    return 'Supprimer définitivement votre compte cloud $product et ses données sur le serveur.';
  }

  @override
  String get accountDeletionDialogTitle => 'Supprimer votre compte ?';

  @override
  String accountDeletionDialogBody(String product) {
    return 'Cette action supprime définitivement votre compte cloud $product et les données conservées pour lui sur notre serveur : sessions, abonnements, conversations, préférences et historiques d\'utilisation. Elle est irréversible.';
  }

  @override
  String get accountDeletionLocalDataNote =>
      'Elle ne supprime pas les données stockées sur cet appareil. Pour les effacer, utilisez « Supprimer toutes les données locales » sous Données locales de l\'agent dans Configuration.';

  @override
  String accountDeletionTypePrompt(String phrase) {
    return 'Pour confirmer, saisissez $phrase ci-dessous, exactement comme affiché (en anglais).';
  }

  @override
  String get accountDeletionPhraseLabel => 'Phrase de confirmation';

  @override
  String get accountDeletionConfirmAction => 'Supprimer mon compte';

  @override
  String get accountDeletionWorking => 'Suppression de votre compte...';

  @override
  String get accountDeletionDone =>
      'Votre compte a été supprimé et vous avez été déconnecté. Les données sur cet appareil n\'ont pas été supprimées.';

  @override
  String get accountDeletionErrorCloudOff =>
      'Les services cloud sont désactivés : rien n\'a été envoyé et votre compte n\'a pas été supprimé. Activez les services cloud dans les réglages généraux, puis réessayez.';

  @override
  String get accountDeletionErrorRateLimited =>
      'Trop de tentatives de suppression. Votre compte n\'a pas été supprimé. Réessayez dans une heure.';

  @override
  String get accountDeletionErrorUnauthorized =>
      'Votre connexion n\'est plus valide : votre compte n\'a pas été supprimé. Reconnectez-vous puis réessayez.';

  @override
  String get accountDeletionErrorSubscriptionActive =>
      'Annulez d\'abord votre forfait payant, puis supprimez votre compte. Votre compte n\'a pas été supprimé et vous êtes toujours connecté.';

  @override
  String get accountDeletionErrorNetwork =>
      'Impossible de joindre le serveur : votre compte n\'a pas été supprimé. Vérifiez votre connexion et réessayez.';

  @override
  String accountDeletionErrorServer(String detail) {
    return 'Le serveur n\'a pas supprimé votre compte ($detail). Vous êtes toujours connecté.';
  }

  @override
  String get adminBackupsTitle => 'Sauvegardes';

  @override
  String get adminBackupsRefresh => 'Actualiser l\'état des sauvegardes';

  @override
  String get adminBackupRestoreReady => 'Restauration prête';

  @override
  String get adminBackupYes => 'Oui';

  @override
  String get adminBackupNo => 'Non';

  @override
  String get adminBackupLastBackup => 'Dernière sauvegarde';

  @override
  String get adminBackupNone => 'Aucune sauvegarde pour l\'instant';

  @override
  String get adminBackupAgeNow => 'À l\'instant';

  @override
  String adminBackupAgeMinutes(int count) {
    return 'il y a $count min';
  }

  @override
  String adminBackupAgeHours(int count) {
    return 'il y a $count h';
  }

  @override
  String adminBackupAgeDays(int count) {
    return 'il y a $count j';
  }

  @override
  String get adminBackupLastVerification => 'Dernière vérification';

  @override
  String get adminBackupVerifyPassed => 'Réussie';

  @override
  String get adminBackupVerifyNotRun => 'Pas encore vérifiée';

  @override
  String adminBackupVerifyFailed(String reason) {
    return 'Échec : $reason';
  }

  @override
  String get adminBackupReasonChecksumMismatch =>
      'le fichier de sauvegarde ne correspond pas à sa somme de contrôle';

  @override
  String get adminBackupReasonFileMissing =>
      'le fichier de sauvegarde est introuvable';

  @override
  String get adminBackupReasonEmptyFile => 'le fichier de sauvegarde est vide';

  @override
  String get adminBackupReasonError =>
      'la vérification s\'est arrêtée à cause d\'une erreur';

  @override
  String get adminBackupReasonUnknown => 'raison inconnue';

  @override
  String get adminBackupNotReadyNoBackup =>
      'Il n\'y a aucune sauvegarde à partir de laquelle restaurer.';

  @override
  String get adminBackupNotReadyNotVerified =>
      'La dernière sauvegarde n\'a pas été vérifiée.';

  @override
  String get adminBackupNotReadyVerificationFailed =>
      'La dernière sauvegarde a échoué à la vérification.';

  @override
  String get adminBackupNotReadyFileMissing =>
      'Le fichier de la dernière sauvegarde est introuvable.';

  @override
  String get adminBackupShowDetails => 'Afficher les détails';

  @override
  String get adminBackupHideDetails => 'Masquer les détails';

  @override
  String get adminBackupRetention => 'Conservation';

  @override
  String adminBackupRetentionValue(int days, int max) {
    return '$days jours, jusqu\'à $max sauvegardes';
  }

  @override
  String get adminBackupAppVersion => 'Version de l\'application';

  @override
  String get adminBackupEnvironment => 'Environnement';

  @override
  String get adminBackupDatabaseReachable => 'Base de données joignable';

  @override
  String get adminBackupLastAttempt => 'Dernière tentative de sauvegarde';

  @override
  String get adminBackupAttemptNotRecorded => 'Non enregistrée';

  @override
  String adminBackupAttemptOk(String when) {
    return 'Réussie $when';
  }

  @override
  String adminBackupAttemptFailed(String when, String reason) {
    return 'Échec $when : $reason';
  }

  @override
  String get adminBackupNoRestoreTest =>
      'La vérification contrôle seulement le fichier de sauvegarde. Aucune restauration d\'essai n\'a été faite.';

  @override
  String get adminBackupErrorUnauthorized =>
      'Votre session a expiré. Reconnectez-vous pour voir l\'état des sauvegardes.';

  @override
  String get adminBackupErrorForbidden =>
      'Votre compte n\'est pas autorisé à voir l\'état des sauvegardes.';

  @override
  String get adminBackupErrorCloudOff =>
      'Les services cloud sont désactivés, l\'état des sauvegardes n\'a donc pas été demandé. Activez-les dans les Paramètres pour le voir.';

  @override
  String get adminBackupErrorNetwork =>
      'Impossible de charger l\'état des sauvegardes. Vérifiez la connexion et réessayez.';

  @override
  String get navHome => 'Accueil';

  @override
  String get navSectionNavigation => 'Navigation';

  @override
  String get navOverview => 'Aperçu';

  @override
  String get navChannels => 'Canaux';

  @override
  String get navSessions => 'Sessions';

  @override
  String get navRuntimes => 'Environnements d\'exécution';

  @override
  String get navUsage => 'Utilisation';

  @override
  String get navSectionManagement => 'Gestion';

  @override
  String get navAgents => 'Agents';

  @override
  String get navSkills => 'Compétences';

  @override
  String get navNodes => 'Nœuds';

  @override
  String get navCronJobs => 'Tâches planifiées';

  @override
  String get navSectionAdvanced => 'Avancé';

  @override
  String get navConfig => 'Configuration';

  @override
  String get navDebug => 'Débogage';

  @override
  String get navLogs => 'Journaux';

  @override
  String get navDocs => 'Documentation';

  @override
  String get bannerNoAgentRuntime => 'Aucun environnement d\'agent';

  @override
  String get bannerRuntimeHealthy => 'Environnement fonctionnel';

  @override
  String get bannerRuntimeOffline => 'Environnement hors ligne';

  @override
  String bannerRuntimeModelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count modèles de l\'environnement',
      one: '1 modèle de l\'environnement',
    );
    return '$_temp0';
  }

  @override
  String trayShow(String productName) {
    return 'Afficher $productName';
  }

  @override
  String get trayHide => 'Réduire dans la barre système';

  @override
  String trayStatusLine(String status) {
    return 'État : $status';
  }

  @override
  String get trayStatusConnected => 'Connecté';

  @override
  String get trayStatusPartiallyConnected => 'Partiellement connecté';

  @override
  String get trayStatusConnecting => 'Connexion en cours...';

  @override
  String get trayStatusDisconnected => 'Déconnecté';

  @override
  String get traySettings => 'Paramètres';

  @override
  String get trayQuit => 'Quitter';

  @override
  String trayTooltip(String productName, String status) {
    return '$productName - $status';
  }

  @override
  String get harnessErrorSessionNotOpened =>
      'Impossible d\'ouvrir une session Hermes pour ce chat.';

  @override
  String get harnessErrorTurnNotAccepted =>
      'Hermes n\'a pas accepté ce message.';

  @override
  String get harnessErrorApprovalUnreadable =>
      'L\'agent a demandé une approbation sous une forme que cette application n\'a pas pu lire, donc cette action n\'a pas été exécutée.';

  @override
  String get harnessErrorUnknown =>
      'L\'agent n\'a pas pu traiter cette demande.';

  @override
  String get configPageBookkeeping => 'Comptabilité';

  @override
  String get configPageBookkeepingSubtitle =>
      'Reçus et CSV bancaire en brouillons à valider';

  @override
  String get bookkeepingTitle => 'Brouillons comptables';

  @override
  String get bookkeepingLocalNote =>
      'Tout reste sur cet appareil. Rien n\'est transmis ni publié : seuls les brouillons que vous confirmez sont exportés dans un fichier CSV que vous enregistrez.';

  @override
  String get bookkeepingOcrNote =>
      'Le texte des reçus est lu sur cet appareil à partir d\'images (PNG, JPG, etc.) et de PDF qui contiennent du texte. Les PDF numérisés sans couche de texte ne peuvent pas être lus, et les PDF ne sont pas offerts dans la version web. La reconnaissance de texte n\'est pas offerte sur toutes les plateformes. Les catégories suggérées viennent d\'un modèle exécuté sur cet ordinateur lorsqu\'il y en a un, sinon de règles par mots-clés. Elles ne sont jamais envoyées à un service infonuagique.';

  @override
  String get bookkeepingImportReceipts => 'Importer des reçus';

  @override
  String get bookkeepingImportBankCsv => 'Importer un CSV bancaire';

  @override
  String bookkeepingExportConfirmed(int count) {
    return 'Exporter les confirmés ($count)';
  }

  @override
  String get bookkeepingChartOfAccounts => 'Plan comptable';

  @override
  String get bookkeepingEmpty =>
      'Aucun brouillon. Importez des images de reçus ou un CSV bancaire.';

  @override
  String get bookkeepingSuggested => 'Suggérée';

  @override
  String get bookkeepingSuggestedByModel => 'Suggérée par le modèle local';

  @override
  String get bookkeepingSuggestedByRules =>
      'Suggérée par les règles de mots-clés';

  @override
  String get bookkeepingConfirmed => 'Confirmé';

  @override
  String get bookkeepingNeedsReview => 'À valider';

  @override
  String get bookkeepingConfirm => 'Confirmer';

  @override
  String get bookkeepingReopen => 'Rouvrir';

  @override
  String get bookkeepingEdit => 'Modifier';

  @override
  String get bookkeepingDelete => 'Supprimer';

  @override
  String get bookkeepingFieldVendor => 'Fournisseur ou description';

  @override
  String get bookkeepingFieldDate => 'Date (AAAA-MM-JJ)';

  @override
  String get bookkeepingFieldTotal => 'Total';

  @override
  String get bookkeepingFieldGst => 'TPS';

  @override
  String get bookkeepingFieldQst => 'TVQ';

  @override
  String get bookkeepingFieldCategory => 'Catégorie';

  @override
  String get bookkeepingUncategorised => 'Sans catégorie';

  @override
  String get bookkeepingInvalidValue => 'Vérifiez la date et les montants.';

  @override
  String get bookkeepingSave => 'Enregistrer';

  @override
  String get bookkeepingCancel => 'Annuler';

  @override
  String get bookkeepingNeedsCategory =>
      'Choisissez une catégorie et saisissez un total non nul avant de confirmer.';

  @override
  String bookkeepingImported(int count) {
    return '$count brouillons ajoutés';
  }

  @override
  String bookkeepingSkippedPdf(String name) {
    return '$name : le texte des PDF ne peut pas être lu sur cette plateforme, non importé.';
  }

  @override
  String bookkeepingSkippedPdfNoText(String name) {
    return '$name : ce PDF n\'a pas de couche de texte (par exemple une numérisation). Les PDF numérisés ne peuvent pas être lus; importez plutôt une photo du reçu. Non importé.';
  }

  @override
  String bookkeepingSkippedPdfUnreadable(String name) {
    return '$name : le PDF est protégé par mot de passe, endommagé ou n\'a pas pu être ouvert, non importé.';
  }

  @override
  String bookkeepingSkippedPdfTooLong(String name) {
    return '$name : le PDF compte trop de pages pour un reçu, non importé.';
  }

  @override
  String bookkeepingSkippedOcr(String name) {
    return '$name : la reconnaissance de texte n\'est pas disponible sur cet appareil, non importé.';
  }

  @override
  String bookkeepingSkippedNoText(String name) {
    return '$name : aucun texte trouvé, non importé.';
  }

  @override
  String bookkeepingSkippedUnsupported(String name) {
    return '$name : type de fichier non pris en charge, non importé.';
  }

  @override
  String bookkeepingSkippedCsv(String name) {
    return '$name : colonnes non reconnues (une date, une description et un montant ou un débit sont requis).';
  }

  @override
  String bookkeepingCsvSkipped(int credits, int unreadable) {
    return '$credits dépôts et $unreadable lignes illisibles ignorés.';
  }

  @override
  String bookkeepingImportFailed(String error) {
    return 'Échec de l\'importation : $error';
  }

  @override
  String get bookkeepingExportNone => 'Aucun brouillon confirmé à exporter.';

  @override
  String bookkeepingExported(int count, String filename) {
    return '$count brouillons confirmés exportés sous $filename';
  }

  @override
  String bookkeepingExportFailed(String error) {
    return 'Échec de l\'exportation : $error';
  }

  @override
  String get bookkeepingAccountCode => 'Code';

  @override
  String get bookkeepingAccountName => 'Nom';

  @override
  String get bookkeepingAccountKeywords =>
      'Mots-clés de suggestion (séparés par des virgules)';

  @override
  String get bookkeepingAddAccount => 'Ajouter un compte';

  @override
  String get bookkeepingAccountCodeTaken => 'Ce code est déjà utilisé.';

  @override
  String get deploymentProfileTitle => 'Profil de déploiement';

  @override
  String get deploymentProfileExplanation =>
      'Personnel : les fournisseurs de modèles cloud facultatifs suivent les interrupteurs Services cloud et modèles cloud, comme avant. Scellé : le modèle fonctionne sur cet ordinateur ou sur une machine locale que nous fournissons, et l\'inférence cloud plus puissante est limitée aux fournisseurs d\'entreprise couverts par un accord de traitement des données. Les services cloud doivent rester activés pour toute inférence cloud. Aucun fournisseur n\'est encore marqué comme couvert par un tel accord : une configuration scellée n\'utilise donc pour l\'instant aucune inférence cloud. Un changement s\'applique pleinement après le redémarrage de l\'application.';

  @override
  String get deploymentProfilePersonal => 'Personnel';

  @override
  String get deploymentProfileSealed => 'Scellé';

  @override
  String get deploymentProfileSaveFailed =>
      'Le profil n\'a pas pu être enregistré. Il n\'a pas été modifié.';

  @override
  String get deploymentProfileConfirmTitle =>
      'Passer à une configuration scellée ?';

  @override
  String get deploymentProfileConfirmBody =>
      'Une configuration scellée garde le modèle en local et limite l\'inférence cloud plus puissante aux fournisseurs d\'entreprise couverts par un accord de traitement des données. Aucun fournisseur n\'est encore marqué comme couvert par un tel accord : aucun modèle cloud ne sera donc proposé. Vous pouvez revenir à Personnel à tout moment.';

  @override
  String get deploymentProfileConfirmCancel => 'Annuler';

  @override
  String get deploymentProfileConfirmAction => 'Passer à scellé';

  @override
  String get sealedLocalModelChecking =>
      'Vérification de la capacité de cet ordinateur à charger un modèle local...';

  @override
  String get sealedLocalModelReadyTitle => 'Modèle local : prêt';

  @override
  String get sealedLocalModelReadyBody =>
      'Cet ordinateur peut héberger un modèle local de bonne qualité, comme l\'exige une configuration scellée.';

  @override
  String get sealedLocalModelNotReadyTitle => 'Modèle local : pas prêt';

  @override
  String get sealedLocalModelNotReadyBody =>
      'Cet ordinateur est en dessous de ce que demande un modèle local. Une machine locale que nous fournissons peut héberger le modèle.';

  @override
  String get sealedLocalModelUnknownTitle => 'Modèle local : inconnu';

  @override
  String get sealedLocalModelUnknownBody =>
      'La vérification du matériel n\'est pas disponible ici ; nous ne pouvons donc pas dire si cet ordinateur peut héberger un modèle local. S\'il ne le peut pas, une machine locale que nous fournissons peut héberger le modèle.';

  @override
  String get codeBlockCopyTooltip => 'Copier le code';

  @override
  String get codeBlockCopied => 'Code copié dans le presse-papiers';

  @override
  String get conversationsTooltip => 'Conversations';

  @override
  String get conversationsTitle => 'Conversations';

  @override
  String get conversationsNew => 'Nouvelle conversation';

  @override
  String get conversationsMain => 'Principale';

  @override
  String get conversationsRename => 'Renommer';

  @override
  String get conversationsRenameTitle => 'Renommer la conversation';

  @override
  String get conversationsMoveToTrash => 'Mettre à la corbeille';

  @override
  String conversationsTrashSection(int count) {
    return 'Corbeille ($count)';
  }

  @override
  String get conversationsTrashEmpty => 'La corbeille est vide.';

  @override
  String get conversationsRestore => 'Restaurer';

  @override
  String get conversationsPurge => 'Supprimer définitivement';

  @override
  String get conversationsTrashed =>
      'Mise à la corbeille sur cet appareil. L\'environnement d\'agent garde sa propre copie et n\'a pas de corbeille ; on ne lui demande de la terminer que si vous supprimez définitivement.';

  @override
  String get conversationsRestored => 'Restaurée depuis la corbeille.';

  @override
  String get conversationsBusy =>
      'Attendez la fin de la réponse avant de changer de conversation.';

  @override
  String get conversationsPurgeApprovalTitle =>
      'Supprimer définitivement une conversation';

  @override
  String conversationsPurgeApprovalSummary(String title, int count) {
    return 'Supprimer définitivement « $title » ($count messages) de cet appareil. Cette action est irréversible.';
  }

  @override
  String get conversationsPurgedNoRuntime =>
      'Supprimée définitivement de cet appareil. Aucune copie de l\'environnement d\'agent n\'y était liée.';

  @override
  String get conversationsPurgedRuntimeEnded =>
      'Supprimée définitivement de cet appareil, et l\'environnement d\'agent a terminé sa copie.';

  @override
  String get conversationsPurgedRuntimeNotReached =>
      'Supprimée définitivement de cet appareil. L\'environnement d\'agent est resté injoignable, sa copie peut donc y rester.';

  @override
  String get conversationsPurgeDenied =>
      'Non supprimée : l\'approbation a été refusée.';

  @override
  String get conversationsPurgeUnavailable =>
      'Non supprimée : les approbations ne sont pas disponibles.';

  @override
  String get conversationsPurgeNotInTrash =>
      'Non supprimée : la conversation n\'est plus dans la corbeille.';

  @override
  String accessProfileStepTitle(String product) {
    return 'Que doit pouvoir faire $product ?';
  }

  @override
  String get accessProfileStepIntro =>
      'Choisissez le point de départ qui vous convient. Chaque profil règle les options ci-dessous et vous pouvez en modifier chacune avant de l\'appliquer. Tout reste modifiable plus tard dans les paramètres.';

  @override
  String get accessProfilePersonalTitle => 'Personnel';

  @override
  String get accessProfilePersonalSummary =>
      'Local d\'abord, comme l\'application fonctionne aujourd\'hui. Les services infonuagiques suivent vos propres interrupteurs. L\'agent ne peut ni contrôler votre écran ni modifier ses propres compétences.';

  @override
  String get accessProfileBusinessTitle => 'Entreprise';

  @override
  String get accessProfileBusinessSummary =>
      'Une configuration scellée pour le travail : le modèle reste local et l\'inférence infonuagique plus lourde est limitée aux fournisseurs liés par une entente de traitement des données. Aucun contrôle de l\'écran ni auto-modification.';

  @override
  String get accessProfileRegulatedTitle => 'Réglementé';

  @override
  String get accessProfileRegulatedSummary =>
      'La configuration la plus stricte : scellée, avec les interrupteurs infonuagiques désactivés. Aucun contrôle de l\'écran ni auto-modification.';

  @override
  String get accessProfileOperatorTitle => 'Opérateur';

  @override
  String get accessProfileOperatorSummary =>
      'Pour ceux qui veulent que l\'agent en fasse plus : le contrôle de l\'écran et l\'auto-amélioration sont demandés, et chacun ne s\'active qu\'après que vous avez lu les risques et confirmé.';

  @override
  String get accessProfileCustomized => 'Personnalisé';

  @override
  String get accessProfileWhatItSets => 'Ce que ce profil règle';

  @override
  String get accessProfileCustomizeTitle => 'Personnaliser';

  @override
  String get accessProfileApply => 'Appliquer ces réglages';

  @override
  String get accessProfileApplying => 'Application en cours…';

  @override
  String get accessSettingDeploymentProfile => 'Profil de déploiement';

  @override
  String get accessSettingCloudOutbound => 'Utilisation de l\'infonuagique';

  @override
  String get accessSettingLocalModel => 'Modèle local requis';

  @override
  String get accessSettingConnectors => 'Portée des connecteurs';

  @override
  String get accessSettingScreenControl => 'Contrôle de l\'écran';

  @override
  String get accessSettingSelfImprovement => 'Auto-amélioration de l\'agent';

  @override
  String get accessSettingApproval => 'Approbation des actions critiques';

  @override
  String get accessSettingLayout => 'Mode d\'affichage';

  @override
  String get accessSettingAudit => 'Visibilité des sauvegardes et de l\'audit';

  @override
  String get accessSettingAttachments =>
      'Partage des pièces jointes avec l\'infonuagique';

  @override
  String get accessValueCloudOff =>
      'Désactivé : les services infonuagiques et l\'interrupteur des modèles infonuagiques sont désactivés';

  @override
  String get accessValueCloudExisting =>
      'Selon vos réglages dans Services infonuagiques (désactivé tant que vous ne l\'activez pas)';

  @override
  String get accessValueOn => 'Activé, après votre confirmation';

  @override
  String get accessValueOff => 'Désactivé';

  @override
  String get accessValueAlwaysOn =>
      'Toujours actif : vous approuvez les courriels, paiements, suppressions et autres actions critiques';

  @override
  String get accessValueNotAvailableYet =>
      'Pas encore disponible. Ce profil ne le modifie pas.';

  @override
  String get accessValueNotAvailableHere =>
      'Non disponible sur cette configuration. Cela exige Hermes sur cet ordinateur, donc cela reste désactivé.';

  @override
  String get accessNoteLocalModel =>
      'Les configurations scellées indiquent dans Paramètres généraux si cet ordinateur peut exécuter un modèle local. Rien n\'en bloque l\'usage pour l\'instant.';

  @override
  String get accessRiskNeedsConfirm =>
      'Votre confirmation est nécessaire. Tant que vous ne confirmez pas, rien ne change.';

  @override
  String get accessRiskConfirm => 'J\'ai lu ceci et je l\'autorise';

  @override
  String get accessRiskScreenTitle => 'Contrôle de l\'écran';

  @override
  String get accessRiskScreenBody =>
      'L\'agent peut voir votre écran et utiliser votre souris et votre clavier par l\'entremise de Hermes. Il peut voir tout ce qui est ouvert, y compris des messages privés et des mots de passe affichés, et il peut cliquer ou écrire à votre place. Vous pouvez le désactiver en tout temps.';

  @override
  String get accessRiskSelfTitle => 'Auto-amélioration de l\'agent';

  @override
  String get accessRiskSelfBody =>
      'L\'agent peut créer, modifier et supprimer ses propres compétences, c\'est-à-dire des instructions et du code qu\'il exécute ensuite. Une erreur ou une mauvaise source pourrait changer son comportement sans que vous examiniez chaque modification. Vous pouvez le désactiver en tout temps; les compétences déjà modifiées le restent.';

  @override
  String get accessRiskSealedTitle => 'Configuration scellée';

  @override
  String get accessRiskSealedBody =>
      'Le modèle doit s\'exécuter sur cet ordinateur ou sur une machine locale que nous fournissons, et l\'inférence infonuagique plus lourde est limitée aux fournisseurs liés par une entente de traitement des données. Aucun fournisseur n\'est marqué comme couvert pour l\'instant, donc aucun modèle infonuagique n\'est proposé. Vous pouvez revenir à Personnel dans les paramètres généraux.';

  @override
  String get accessApplyTitle => 'Résultat';

  @override
  String get accessApplyApplied => 'Enregistré';

  @override
  String get accessApplyUnchanged => 'Déjà réglé';

  @override
  String get accessApplyNotConfirmed => 'Non confirmé, donc inchangé';

  @override
  String get accessApplyFailed =>
      'Impossible à enregistrer ou à confirmer. Rien n\'a été modifié.';

  @override
  String get accessApplyUnavailable => 'Non disponible, inchangé';

  @override
  String get accessApplyDone =>
      'Ces réglages sont enregistrés. Vous pouvez les modifier plus tard dans les paramètres.';

  @override
  String get accessApplyIncomplete =>
      'Certains réglages n\'ont pas été modifiés. Ce qui est affiché ci-dessus est ce qui est en vigueur.';

  @override
  String get selfImprovementTitle => 'Auto-amélioration de l\'agent';

  @override
  String get selfImprovementExplanation =>
      'Désactivée par défaut. Lorsqu\'elle est activée, l\'agent peut créer, modifier et supprimer ses propres compétences.';

  @override
  String get selfImprovementUnavailable =>
      'Non disponible sur cette configuration. Cela exige Hermes sur cet ordinateur, donc cela reste désactivé.';

  @override
  String get selfImprovementFailed =>
      'Le changement n\'a pas pu être enregistré ni confirmé. Rien n\'a été modifié.';

  @override
  String get selfImprovementAuditFailed =>
      'Le changement n\'a pas pu être inscrit au journal d\'audit, donc il n\'a pas été effectué.';

  @override
  String get selfImprovementConfirmAction => 'Autoriser';

  @override
  String get selfImprovementConfirmCancel => 'Annuler';

  @override
  String get configPageKnowledge => 'Documents d\'entreprise';

  @override
  String get configPageKnowledgeSubtitle =>
      'Dossiers que vous autorisez à interroger sur cet appareil';

  @override
  String get knowledgeTitle => 'Documents d\'entreprise';

  @override
  String get knowledgeIntro =>
      'Choisissez les dossiers que l\'application peut lire. Seuls ces dossiers sont indexés, sur cet appareil. Retirez un dossier pour supprimer son index.';

  @override
  String get knowledgeUnsupported =>
      'Non disponible dans l\'application web. Ouvrez l\'application de bureau pour indexer des dossiers locaux.';

  @override
  String get knowledgeAddFolder => 'Ajouter un dossier';

  @override
  String get knowledgeNoFolders =>
      'Aucun dossier autorisé pour l\'instant. Rien n\'est lu.';

  @override
  String get knowledgeReindexAll => 'Tout réindexer';

  @override
  String get knowledgeReindexFolder => 'Réindexer';

  @override
  String get knowledgeRemoveFolder => 'Retirer';

  @override
  String knowledgeFolderFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fichiers indexés',
      one: '1 fichier indexé',
    );
    return '$_temp0';
  }

  @override
  String knowledgeFolderChunks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count passages',
      one: '1 passage',
    );
    return '$_temp0';
  }

  @override
  String knowledgeLastIndexed(String when) {
    return 'Dernier fichier indexé : $when';
  }

  @override
  String get knowledgeNeverIndexed => 'Rien d\'indexé pour l\'instant';

  @override
  String knowledgeLastRun(
    int indexed,
    int unchanged,
    int removed,
    int skipped,
  ) {
    return 'Dernière réindexation : $indexed nouveaux ou modifiés, $unchanged inchangés, $removed retirés, $skipped ignorés';
  }

  @override
  String get knowledgeSearchKeyword =>
      'Mode de recherche : mots-clés seulement. Aucun modèle d\'embeddings n\'a été trouvé sur cet ordinateur (Ollama ou LM Studio), donc rien n\'est vectorisé.';

  @override
  String knowledgeSearchSemantic(String provider, String model) {
    return 'Mode de recherche : embeddings locaux, $provider, modèle $model. Les passages sont vectorisés sur cet ordinateur seulement.';
  }

  @override
  String knowledgeSearchPartial(
    String provider,
    String model,
    int embedded,
    int total,
  ) {
    return 'Un modèle d\'embeddings a été trouvé sur cet ordinateur ($provider, modèle $model), mais seulement $embedded passages sur $total sont vectorisés avec lui. La recherche utilise les mots-clés jusqu\'à la réindexation.';
  }

  @override
  String get knowledgeEmbeddingLocalServer => 'un serveur local';

  @override
  String get knowledgeEmbeddingNote =>
      'Les embeddings viennent d\'un serveur de modèles sur cet ordinateur (Ollama ou LM Studio, adresses locales seulement). Rien n\'est envoyé dans le nuage. Si aucun n\'est trouvé, ou s\'il cesse de répondre, l\'application utilise la recherche par mots-clés, sans erreur.';

  @override
  String get knowledgeEmbeddingRecheck =>
      'Chercher de nouveau un modèle d\'embeddings';

  @override
  String get knowledgeLimits =>
      'Fichiers texte brut, Markdown et PDF (.txt, .md, .pdf), jusqu\'à 1 Mio chacun et 2000 fichiers par dossier. Les PDF de plus de 200 pages sont ignorés. Les liens qui mènent hors d\'un dossier sont ignorés.';

  @override
  String get knowledgePdfNote =>
      'Les PDF sont indexés à partir de leur couche de texte, lue sur cet appareil. Les PDF numérisés, faits d\'images, n\'ont pas de couche de texte et sont ignorés : le texte contenu dans les images n\'est pas lu.';

  @override
  String knowledgeFolderNoTextLayer(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count PDF n\'ont pas de couche de texte et ne sont pas consultables',
      one: '1 PDF n\'a pas de couche de texte et n\'est pas consultable',
    );
    return '$_temp0';
  }

  @override
  String knowledgeFileNoTextLayer(String name) {
    return '$name : pas de couche de texte (numérisé)';
  }

  @override
  String knowledgeLastRunUnreadable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count PDF n\'ont pas pu être lus (protégés par mot de passe ou endommagés)',
      one: '1 PDF n\'a pas pu être lu (protégé par mot de passe ou endommagé)',
    );
    return '$_temp0';
  }

  @override
  String get knowledgeUseDocumentsTitle =>
      'Utiliser mes documents dans le chat';

  @override
  String get knowledgeUseDocumentsSubtitle =>
      'Désactivé par défaut. Une fois activé, chaque message du chat est recherché dans les dossiers ci-dessus sur cet appareil, et les meilleurs passages correspondants sont envoyés à votre agent avec le message. La réponse les liste.';

  @override
  String get knowledgeUseDocumentsCloudNote =>
      'Tant que les services cloud sont désactivés, aucun texte de document n\'est envoyé : l\'application ne peut pas vérifier que le modèle de votre agent s\'exécute sur cet appareil.';

  @override
  String get knowledgeUseDocumentsSaveFailed =>
      'Le réglage n\'a pas pu être enregistré.';

  @override
  String get knowledgeSourcesTitle => 'Sources envoyées avec ce message';

  @override
  String knowledgeSourceLine(int n, String file, int start, int end) {
    return '[$n] $file, caractères $start-$end';
  }

  @override
  String knowledgeSourceLineWithPage(int n, String file, int page) {
    return '[$n] $file, p. $page';
  }

  @override
  String get knowledgeSourceCited => 'citée dans la réponse';

  @override
  String get knowledgeSourceNotCited => 'envoyée, non citée';

  @override
  String knowledgeUnknownMarkers(String markers) {
    return 'La réponse mentionne $markers, qui ne faisaient pas partie des passages envoyés.';
  }

  @override
  String get knowledgeNoticeCloudOff =>
      '« Utiliser mes documents » est activé, mais les services cloud sont désactivés et l\'application ne peut pas vérifier que le modèle de votre agent s\'exécute sur cet appareil : aucun texte de document n\'a été envoyé.';

  @override
  String get knowledgeNoticeNoPassages =>
      'Aucun passage de vos dossiers autorisés ne correspond à ce message : aucun texte de document n\'a été envoyé.';

  @override
  String get knowledgeNoticeUnavailable =>
      'La recherche dans vos documents a échoué : aucun texte de document n\'a été envoyé.';

  @override
  String get knowledgeAddedFolder => 'Dossier ajouté. Réindexez pour le lire.';

  @override
  String get knowledgeAlreadyPermitted => 'Ce dossier est déjà autorisé.';

  @override
  String get knowledgeOverlaps =>
      'Ce dossier chevauche un dossier déjà autorisé.';

  @override
  String get knowledgeFolderNotFound => 'Ce dossier est introuvable.';

  @override
  String get knowledgeAddNotAvailable =>
      'Les dossiers ne peuvent pas être ajoutés sur cette plateforme.';

  @override
  String get knowledgeRemoved => 'Dossier retiré et son index supprimé.';

  @override
  String knowledgeReindexFailed(String error) {
    return 'Échec de la réindexation : $error';
  }

  @override
  String get knowledgeReindexing => 'Indexation...';

  @override
  String get knowledgeRemoveConfirmTitle => 'Retirer ce dossier ?';

  @override
  String get knowledgeRemoveConfirmBody =>
      'Son index sur cet appareil est supprimé. Les fichiers eux-mêmes ne sont pas touchés.';

  @override
  String get knowledgeCancel => 'Annuler';

  @override
  String get imapDesktopOnly =>
      'L\'accès à la boîte courriel est offert dans l\'application de bureau seulement.';

  @override
  String imapIntro(String product) {
    return '$product ne contacte que le serveur de courriel que vous indiquez, directement depuis cet appareil, et seulement quand vous appuyez sur Tester la connexion ou Connecter. La connexion doit utiliser TLS. Votre mot de passe est gardé dans le stockage sécurisé de cet appareil.';
  }

  @override
  String get imapHostLabel => 'Serveur de courriel (hôte IMAP)';

  @override
  String get imapPortLabel => 'Port';

  @override
  String get imapUsernameLabel => 'Nom d\'utilisateur';

  @override
  String get imapPasswordLabel => 'Mot de passe ou mot de passe d\'application';

  @override
  String get imapSecurityLabel => 'Sécurité de la connexion';

  @override
  String get imapSecurityTls => 'TLS (habituellement le port 993)';

  @override
  String get imapSecurityStartTls => 'STARTTLS (habituellement le port 143)';

  @override
  String get imapTestButton => 'Tester la connexion';

  @override
  String get imapConnectButton => 'Connecter';

  @override
  String get imapTesting => 'Contact du serveur de courriel...';

  @override
  String get imapTestOk =>
      'Connexion au serveur de courriel réussie. Rien n\'a été lu ni modifié.';

  @override
  String get imapNeedsTest =>
      'Testez d\'abord la connexion. Connecter reste désactivé tant qu\'elle ne fonctionne pas.';

  @override
  String get imapDraftsToggle => 'Autoriser les brouillons dans l\'application';

  @override
  String imapDraftsExplain(String product) {
    return 'Désactivé par défaut : l\'accès est en lecture seule. Activé, un agent peut écrire des brouillons qui restent dans $product. Rien n\'est envoyé et rien n\'est écrit dans votre boîte courriel. Les brouillons ne sont gardés qu\'en mémoire et sont perdus à la fermeture de l\'application.';
  }

  @override
  String imapConnectedAs(String account) {
    return 'Connecté en tant que $account';
  }

  @override
  String get imapAccessReadOnly => 'Accès : lecture seule';

  @override
  String get imapAccessDrafts =>
      'Accès : lecture et création de brouillons dans l\'application';

  @override
  String get imapRevokeButton => 'Déconnecter et supprimer le mot de passe';

  @override
  String get imapRevoked =>
      'Déconnecté. Le mot de passe enregistré a été supprimé de cet appareil. Pour qu\'un mot de passe d\'application cesse de fonctionner, retirez-le chez votre fournisseur de courriel.';

  @override
  String get imapConnectedOk => 'Connecté.';

  @override
  String get imapErrUnreachable =>
      'Impossible de joindre le serveur de courriel. Vérifiez le serveur et le port.';

  @override
  String get imapErrTimeout =>
      'Le serveur de courriel n\'a pas répondu à temps.';

  @override
  String get imapErrTls =>
      'Impossible d\'établir une connexion sécurisée. Le certificat n\'a pas été accepté, ou le serveur n\'offre pas TLS sur ce port.';

  @override
  String get imapErrAuth =>
      'Le serveur de courriel a refusé le nom d\'utilisateur ou le mot de passe.';

  @override
  String get imapErrInvalid =>
      'Vérifiez le serveur, le port, le nom d\'utilisateur et le mot de passe. Les connexions non chiffrées ne sont pas permises.';

  @override
  String get imapErrGeneric =>
      'Le serveur de courriel a donné une réponse inattendue.';

  @override
  String get imapAlreadyConnected => 'Cette boîte courriel est déjà connectée.';

  @override
  String imapLimitReached(int limit) {
    return 'Vous pouvez connecter jusqu\'à $limit boîtes courriel. Déconnectez-en une pour en ajouter une autre.';
  }

  @override
  String get imapAddAnother => 'Ajouter une autre boîte courriel';

  @override
  String get adminMachineTitle => 'Cet ordinateur';

  @override
  String get adminMachineLabel => 'Nom';

  @override
  String get adminMachineLabelNotSet => 'Non défini';

  @override
  String get adminMachineEditLabel => 'Modifier le nom';

  @override
  String get adminMachineLabelHint => 'Un nom court, par exemple Accueil';

  @override
  String get adminMachineSave => 'Enregistrer';

  @override
  String get adminMachineCancel => 'Annuler';

  @override
  String get adminMachineErrorAddress =>
      'Utilisez un nom simple. Les adresses réseau ne sont pas permises.';

  @override
  String get adminMachineErrorEmpty => 'Entrez un nom.';

  @override
  String get adminMachineErrorTooLong => 'Utilisez 40 caractères ou moins.';

  @override
  String get adminMachineRole => 'Rôle';

  @override
  String get adminMachineRoleHub => 'Centre (hub)';

  @override
  String get adminMachineHealth => 'État';

  @override
  String get adminMachineHealthRunning => 'Routeur local en marche';

  @override
  String get adminMachineHealthStopped => 'Routeur local arrêté';

  @override
  String get adminMachineNotAvailable => 'Non disponible dans cette version';

  @override
  String get adminMachineNote =>
      'Le nom reste sur cet appareil. Les adresses réseau ne sont jamais affichées.';

  @override
  String get hermesInstallTitle => 'Installer Hermes';

  @override
  String hermesInstallIntro(String product, String version) {
    return '$product fonctionne avec Hermes, l\'agent qui s\'exécute sur cet ordinateur. $product a été testé avec Hermes $version. Une version plus récente fonctionne aussi. L\'installation télécharge Hermes depuis sa version GitHub, et seulement après votre clic sur Installer.';
  }

  @override
  String get hermesInstallChecking => 'Recherche de Hermes sur cet ordinateur…';

  @override
  String get hermesInstallUnsupported =>
      'L\'installation de Hermes est disponible uniquement dans l\'application de bureau.';

  @override
  String get hermesInstallAbsent =>
      'Hermes n\'est pas installé sur cet ordinateur.';

  @override
  String hermesInstallMatch(String version, String product) {
    return 'Hermes $version est installé. C\'est la version avec laquelle $product a été testé.';
  }

  @override
  String hermesInstallOlder(String installed, String product, String version) {
    return 'Hermes $installed est installé. $product a été testé avec la version $version. Vous pouvez passer à cette version.';
  }

  @override
  String hermesInstallNewer(String installed, String product, String version) {
    return 'Hermes $installed est installé. $product a été testé avec la version $version, et les versions plus récentes fonctionnent aussi. Rien à installer.';
  }

  @override
  String hermesInstallUnknown(String version) {
    return 'Un lanceur Hermes a été trouvé, mais sa version n\'a pas pu être lue. Vous pouvez installer la version prise en charge $version.';
  }

  @override
  String hermesInstallButton(String version) {
    return 'Installer Hermes $version';
  }

  @override
  String get hermesInstallProgress =>
      'Installation de Hermes en cours. Cela peut prendre plusieurs minutes. Vous pouvez annuler à tout moment.';

  @override
  String get hermesStepClone => 'Hermes téléchargé';

  @override
  String get hermesStepSetup => 'Dépendances installées';

  @override
  String get hermesStepVerifyVersion => 'Version installée vérifiée';

  @override
  String get hermesStepStart => 'Hermes démarré';

  @override
  String get hermesStepHealth => 'Contrôle de santé sur cet ordinateur';

  @override
  String hermesReportInstalled(String version) {
    return 'Installé : Hermes $version';
  }

  @override
  String get hermesReportModelNone =>
      'Modèle : aucun chargé. Le choix d\'un modèle est une étape distincte qui ne fait pas partie de cette installation.';

  @override
  String hermesReportModels(String models) {
    return 'Modèle : $models';
  }

  @override
  String hermesReportReady(String version) {
    return 'Prêt. Hermes $version s\'exécute sur cet ordinateur et répond aux contrôles de santé.';
  }

  @override
  String get hermesReportNotReady => 'Pas prêt.';

  @override
  String get hermesFailUnsupported =>
      'L\'installation de Hermes est disponible uniquement dans l\'application de bureau.';

  @override
  String get hermesFailClone =>
      'Hermes n\'a pas pu être téléchargé depuis GitHub. Vérifiez votre connexion Internet, puis réessayez.';

  @override
  String get hermesFailSetup =>
      'Les dépendances de Hermes n\'ont pas pu être installées.';

  @override
  String hermesFailVersion(String version) {
    return 'Hermes n\'est pas la version prise en charge $version.';
  }

  @override
  String get hermesFailStart => 'Hermes n\'a pas pu être démarré.';

  @override
  String get hermesFailHealth =>
      'Hermes a été installé mais n\'a pas répondu à son contrôle de santé à temps.';

  @override
  String get hermesFailCancelled =>
      'Installation annulée. Rien d\'autre n\'a été modifié.';

  @override
  String get hermesFailBudget =>
      'L\'installation a dépassé le temps alloué et a été arrêtée.';

  @override
  String get emailTriageAccountLabel => 'Boîte courriel';

  @override
  String get emailTriageAccountAll => 'Toutes les boîtes courriel';

  @override
  String emailTriageDraftMailbox(String alias) {
    return 'Boîte courriel : $alias';
  }

  @override
  String get commonInitializationError => 'Erreur d\'initialisation';

  @override
  String commonErrorMessage(String error) {
    return 'Erreur : $error';
  }

  @override
  String get egressLedgerTileTitle => 'Journal de l\'activité réseau';

  @override
  String get egressLedgerTileSubtitle =>
      'Voir quels hôtes cette application a contactés ou refusé de contacter.';

  @override
  String get egressLedgerTitle => 'Journal de l\'activité réseau';

  @override
  String get egressLedgerLocalNote =>
      'Cette liste est conservée uniquement sur cet appareil et n\'est jamais envoyée ni exportée. Chaque entrée contient le nom de l\'hôte, la raison et l\'heure, rien d\'autre. Seules les entrées les plus récentes sont conservées.';

  @override
  String get egressLedgerRefresh => 'Actualiser';

  @override
  String get egressLedgerFilterAll => 'Tout';

  @override
  String get egressLedgerFilterAllowed => 'Autorisés';

  @override
  String get egressLedgerFilterBlocked => 'Bloqués';

  @override
  String get egressLedgerAllowed => 'Autorisé';

  @override
  String get egressLedgerBlocked => 'Bloqué';

  @override
  String get egressLedgerEmpty =>
      'Aucune activité réseau n\'a encore été enregistrée.';

  @override
  String get egressLedgerEmptyFiltered =>
      'Aucune entrée ne correspond à ce filtre.';

  @override
  String get egressLedgerLoadFailed =>
      'Impossible de lire le journal sur cet appareil.';

  @override
  String get egressLedgerReasonLocal => 'Cet ordinateur ou le réseau local';

  @override
  String get egressLedgerReasonRegistered => 'Hôte enregistré';

  @override
  String get egressLedgerReasonUserConfigured =>
      'Point d\'accès que vous avez configuré';

  @override
  String get egressLedgerReasonUnregistered => 'Non enregistré, donc refusé';

  @override
  String get agentActionsTitle => 'Actions de l\'agent irréversibles';

  @override
  String get agentActionsNote =>
      'Ces actions sont refusées à moins que vous ne les activiez ici.';

  @override
  String get agentActionsEmailLabel => 'Envoyer des courriels';

  @override
  String get agentActionsPaymentLabel => 'Effectuer des paiements';

  @override
  String get agentActionsDeleteLabel => 'Supprimer des données';

  @override
  String get agentActionsFailed =>
      'Le changement n\'a pas pu être enregistré ou confirmé. Il n\'a pas été appliqué.';

  @override
  String get agentActionsConfirmEmailTitle =>
      'Autoriser l\'agent à envoyer des courriels ?';

  @override
  String get agentActionsConfirmEmailBody =>
      'L\'agent pourra envoyer des courriels en votre nom, sans redemander. Un courriel envoyé ne peut pas être repris. Vous pouvez le désactiver à tout moment.';

  @override
  String get agentActionsConfirmPaymentTitle =>
      'Autoriser l\'agent à effectuer des paiements ?';

  @override
  String get agentActionsConfirmPaymentBody =>
      'L\'agent pourra dépenser votre argent, sans redemander. Les paiements ne sont pas toujours remboursables. Vous pouvez le désactiver à tout moment.';

  @override
  String get agentActionsConfirmDeleteTitle =>
      'Autoriser l\'agent à supprimer des données ?';

  @override
  String get agentActionsConfirmDeleteBody =>
      'L\'agent pourra supprimer des fichiers et des données, sans redemander. Les données supprimées peuvent être irrécupérables. Vous pouvez le désactiver à tout moment.';

  @override
  String get agentActionsConfirmAction => 'Autoriser';

  @override
  String get agentActionsConfirmCancel => 'Annuler';
}
