import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:webview_flutter/webview_flutter.dart';

const String _interstitialAdUnitId =
    'ca-app-pub-1701028816131365/2603563597';

const String _rewardedAdUnitId =
    'ca-app-pub-1701028816131365/1429907710';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  await MobileAds.instance.initialize();
  runApp(const AhsapEpoksiApp());
}

class AhsapEpoksiApp extends StatelessWidget {
  const AhsapEpoksiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Doku Puzzle: Bulmaca',
      home: PuzzleGamePage(),
    );
  }
}

class PuzzleGamePage extends StatefulWidget {
  const PuzzleGamePage({super.key});

  @override
  State<PuzzleGamePage> createState() => _PuzzleGamePageState();
}

class _PuzzleGamePageState extends State<PuzzleGamePage> {
  late final WebViewController _controller;
  InterstitialAd? _interstitialAd;
  RewardedAd? _rewardedAd;
  bool _isLoadingInterstitial = false;
  bool _isLoadingRewarded = false;
  Timer? _interstitialRetryTimer;
  Timer? _rewardedRetryTimer;

  @override
  void initState() {
    super.initState();
    _loadInterstitialAd();
    _loadRewardedAd();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF1A120B))
      ..addJavaScriptChannel(
        'AdBridge',
        onMessageReceived: (JavaScriptMessage message) {
          _handleAdCommand(message.message.trim());
        },
      )
      ..loadFlutterAsset('assets/index.html');
  }

  void _runJs(String js) {
    _controller.runJavaScript(js);
  }

  void _scheduleInterstitialRetry({int seconds = 15}) {
    _interstitialRetryTimer?.cancel();
    _interstitialRetryTimer = Timer(Duration(seconds: seconds), () {
      if (mounted && _interstitialAd == null && !_isLoadingInterstitial) {
        _loadInterstitialAd();
      }
    });
  }

  void _scheduleRewardedRetry({int seconds = 12}) {
    _rewardedRetryTimer?.cancel();
    _rewardedRetryTimer = Timer(Duration(seconds: seconds), () {
      if (mounted && _rewardedAd == null && !_isLoadingRewarded) {
        _loadRewardedAd();
      }
    });
  }

  void _loadInterstitialAd() {
    if (_isLoadingInterstitial || _interstitialAd != null) return;
    _isLoadingInterstitial = true;

    InterstitialAd.load(
      adUnitId: _interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (InterstitialAd ad) {
          _isLoadingInterstitial = false;
          _interstitialRetryTimer?.cancel();
          _interstitialAd = ad;
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (InterstitialAd ad) {
              ad.dispose();
              _interstitialAd = null;
              _runJs(
                'if (window.GameBridge && typeof window.GameBridge.onInterstitialClosed === "function") { window.GameBridge.onInterstitialClosed(); }',
              );
              _loadInterstitialAd();
            },
            onAdFailedToShowFullScreenContent: (InterstitialAd ad, AdError error) {
              ad.dispose();
              _interstitialAd = null;
              _runJs(
                'if (window.GameBridge && typeof window.GameBridge.onInterstitialClosed === "function") { window.GameBridge.onInterstitialClosed(); }',
              );
              _scheduleInterstitialRetry(seconds: 10);
            },
          );
        },
        onAdFailedToLoad: (LoadAdError error) {
          _isLoadingInterstitial = false;
          _interstitialAd = null;
          _scheduleInterstitialRetry(seconds: 15);
        },
      ),
    );
  }

  void _loadRewardedAd() {
    if (_isLoadingRewarded || _rewardedAd != null) return;
    _isLoadingRewarded = true;

    RewardedAd.load(
      adUnitId: _rewardedAdUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (RewardedAd ad) {
          _isLoadingRewarded = false;
          _rewardedRetryTimer?.cancel();
          _rewardedAd = ad;
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (RewardedAd ad) {
              ad.dispose();
              _rewardedAd = null;
              _loadRewardedAd();
            },
            onAdFailedToShowFullScreenContent: (RewardedAd ad, AdError error) {
              ad.dispose();
              _rewardedAd = null;
              _runJs(
                'if (window.GameBridge && typeof window.GameBridge.onRewardedFailed === "function") { window.GameBridge.onRewardedFailed(); }',
              );
              _scheduleRewardedRetry(seconds: 10);
            },
          );
        },
        onAdFailedToLoad: (LoadAdError error) {
          _isLoadingRewarded = false;
          _rewardedAd = null;
          _scheduleRewardedRetry(seconds: 12);
        },
      ),
    );
  }

  void _handleAdCommand(String rawMessage) {
    String action = rawMessage;

    if (rawMessage.startsWith('{')) {
      try {
        final decoded = jsonDecode(rawMessage);
        if (decoded is Map<String, dynamic> && decoded['action'] is String) {
          action = decoded['action'] as String;
        }
      } catch (_) {}
    }

    if (action == 'show_interstitial') {
      if (_interstitialAd != null) {
        _interstitialAd!.show();
      } else {
        _loadInterstitialAd();
        _runJs(
          'if (window.GameBridge && typeof window.GameBridge.onInterstitialClosed === "function") { window.GameBridge.onInterstitialClosed(); }',
        );
      }
    } else if (action == 'show_rewarded') {
      if (_rewardedAd != null) {
        _rewardedAd!.show(
          onUserEarnedReward: (AdWithoutView ad, RewardItem reward) {
            _runJs(
              'if (window.GameBridge && typeof window.GameBridge.onRewardedEarned === "function") { window.GameBridge.onRewardedEarned(); }',
            );
          },
        );
      } else {
        _loadRewardedAd();
        _runJs(
          'if (window.GameBridge && typeof window.GameBridge.onRewardedFailed === "function") { window.GameBridge.onRewardedFailed(); }',
        );
      }
    }
  }

  @override
  void dispose() {
    _interstitialRetryTimer?.cancel();
    _rewardedRetryTimer?.cancel();
    _interstitialAd?.dispose();
    _rewardedAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A120B),
      body: SafeArea(
        child: WebViewWidget(controller: _controller),
      ),
    );
  }
}
