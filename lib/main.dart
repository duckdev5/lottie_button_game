import 'dart:convert';
import 'dart:math';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ChangeNotifierProvider(
      create: (context) => WordGameProvider(),
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Local WordMatch',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const ConnectivityWrapper(child: GameScreen()),
    );
  }
}

// --- Data Models ---

class WordPair {
  final String en;
  final String tr;
  WordPair({required this.en, required this.tr});

  factory WordPair.fromJson(Map<String, dynamic> json) {
    return WordPair(en: json['en'], tr: json['tr']);
  }
}

class GameItem {
  final String text;
  final String matchValue; // The translated value it should match
  bool isMatched;
  bool isWrong;

  GameItem({
    required this.text,
    required this.matchValue,
    this.isMatched = false,
    this.isWrong = false,
  });
}

// --- Provider ---

class WordGameProvider extends ChangeNotifier {
  int _score = 0;
  int _highScore = 0;
  List<WordPair> _allWords = [];
  List<GameItem> _leftColumn = [];
  List<GameItem> _rightColumn = [];
  int? _selectedLeft;
  int? _selectedRight;

  int get score => _score;
  int get highScore => _highScore;
  List<GameItem> get leftColumn => _leftColumn;
  List<GameItem> get rightColumn => _rightColumn;
  int? get selectedLeft => _selectedLeft;
  int? get selectedRight => _selectedRight;

  int _itemCount = 6;
  int get itemCount => _itemCount;

  WordGameProvider() {
    _init();
  }

  Future<void> _init() async {
    await _loadHighScore();
    await _loadWords();
    _resetGameItems();
  }

  void updateItemCount(int count) {
    if (_itemCount == count) return;
    _itemCount = count;
    _resetGameItems();
  }

  Future<void> _loadHighScore() async {
    final prefs = await SharedPreferences.getInstance();
    _highScore = prefs.getInt('highScore') ?? 0;
    notifyListeners();
  }

  Future<void> _saveHighScore() async {
    if (_score > _highScore) {
      _highScore = _score;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('highScore', _highScore);
      notifyListeners();
    }
  }

  Future<void> _loadWords() async {
    try {
      final String response = await rootBundle.loadString('assets/kelimeler.json');
      final data = json.decode(response) as List;
      _allWords = data.map((json) => WordPair.fromJson(json)).toList();
    } catch (e) {
      debugPrint("Error loading words: $e");
    }
  }

  void _resetGameItems() {
    if (_allWords.isEmpty) return;
    
    final random = Random();
    List<WordPair> pool = List.from(_allWords)..shuffle(random);
    List<WordPair> selection = pool.take(_itemCount).toList();

    _leftColumn = selection.map((wp) => GameItem(text: wp.tr, matchValue: wp.en)).toList();
    _rightColumn = selection.map((wp) => GameItem(text: wp.en, matchValue: wp.tr)).toList()..shuffle(random);

    _selectedLeft = null;
    _selectedRight = null;
    notifyListeners();
  }

  void selectLeft(int index) {
    if (_leftColumn[index].isMatched) return;
    _selectedLeft = index;
    _checkMatch();
    notifyListeners();
  }

  void selectRight(int index) {
    if (_rightColumn[index].isMatched) return;
    _selectedRight = index;
    _checkMatch();
    notifyListeners();
  }

  void _checkMatch() {
    if (_selectedLeft != null && _selectedRight != null) {
      final leftItem = _leftColumn[_selectedLeft!];
      final rightItem = _rightColumn[_selectedRight!];

      if (leftItem.text == rightItem.matchValue) {
        // Correct Match
        leftItem.isMatched = true;
        rightItem.isMatched = true;
        _score += 10;
        _saveHighScore();
        
        // Brief delay before replacing
        Timer(const Duration(milliseconds: 600), () {
          _replaceMatchedItems(_selectedLeft!, _selectedRight!);
        });
      } else {
        // Wrong Match
        _score = max(0, _score - 5);
        _selectedLeft = null;
        _selectedRight = null;
      }
      notifyListeners();
    }
  }

  void _replaceMatchedItems(int leftIdx, int rightIdx) {
    final random = Random();
    // Pick 1 new word pair that isn't currently in either column
    final currentLeftTexts = _leftColumn.map((e) => e.text).toSet();
    final availablePool = _allWords.where((wp) => !currentLeftTexts.contains(wp.tr)).toList();
    
    if (availablePool.isNotEmpty) {
      final newPair = availablePool[random.nextInt(availablePool.length)];
      
      _leftColumn[leftIdx] = GameItem(text: newPair.tr, matchValue: newPair.en);
      _rightColumn[rightIdx] = GameItem(text: newPair.en, matchValue: newPair.tr);
      
      // Reshuffle right column to keep it challenging? 
      // Requirement says "Replace those two specific slots with new random words".
      // We keep the positions but change the content.
    }
    
    _selectedLeft = null;
    _selectedRight = null;
    notifyListeners();
  }
}

// --- Widgets ---

class LottieButton extends StatefulWidget {
  final String text;
  final bool isSelected;
  final bool isMatched;
  final VoidCallback onTap;

  const LottieButton({
    super.key,
    required this.text,
    required this.isSelected,
    required this.isMatched,
    required this.onTap,
  });

  @override
  State<LottieButton> createState() => _LottieButtonState();
}

class _LottieButtonState extends State<LottieButton> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  // Refined Scaling: 2.25x (180px height)
  static const double maxOffset = 14.0;
  // Shifting text significantly higher to center it on the Lottie's face


  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    _controller.forward().then((_) => _controller.reverse());
    widget.onTap();
  }

  Color _getOverlayColor() {
    if (widget.isMatched) return Colors.blue.withOpacity(0.7);
    if (widget.isSelected) return Colors.orange.withOpacity(0.7);
    return Colors.green.withOpacity(0.7);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _handleTap,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Lottie Base
          Transform.scale(
            scale: 1.8,
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(_getOverlayColor(), BlendMode.modulate),
              child: Lottie.asset(
                'assets/lottie_button.json',
                controller: _controller,
                animate: false,
                repeat: false,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    margin: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: _getOverlayColor().withOpacity(0.3),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: _getOverlayColor(), width: 4),
                    ),
                  );
                },
              ),
            ),
          ),
          // Text Overlay
          AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              double currentY = -34.0 + (_controller.value * maxOffset);
              return Transform.translate(
                offset: Offset(0, currentY),
                child: child,
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40.0),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.text,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    shadows: [
                      Shadow(offset: Offset(1.5, 1.5), blurRadius: 3, color: Colors.black54),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ConnectivityWrapper extends StatefulWidget {
  final Widget child;
  const ConnectivityWrapper({super.key, required this.child});

  @override
  State<ConnectivityWrapper> createState() => _ConnectivityWrapperState();
}

class _ConnectivityWrapperState extends State<ConnectivityWrapper> {
  late StreamSubscription<List<ConnectivityResult>> _subscription;
  bool _isConnected = true;

  @override
  void initState() {
    super.initState();
    _checkInitial();
    _subscription = Connectivity().onConnectivityChanged.listen((List<ConnectivityResult> results) {
      setState(() {
        _isConnected = !results.contains(ConnectivityResult.none);
      });
    });
  }

  Future<void> _checkInitial() async {
    final results = await Connectivity().checkConnectivity();
    setState(() {
      _isConnected = !results.contains(ConnectivityResult.none);
    });
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (!_isConnected)
          Material(
            color: Colors.transparent,
            child: Container(
              color: Colors.black.withOpacity(0.85),
              width: double.infinity,
              height: double.infinity,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.wifi_off, color: Colors.white, size: 80),
                  const SizedBox(height: 20),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 30),
                    child: Text(
                      "Lütfen internetinizi açın.\n(Skor senkronizasyonu için gereklidir)",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class GameScreen extends StatelessWidget {
  const GameScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<WordGameProvider>();

    return Scaffold(
      backgroundColor: const Color(0xFF1E1E2C),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Header is ~80px, calculate count based on remaining space
            // Aim for ~100px per item
            double availableHeight = constraints.maxHeight - 80;
            int count = (availableHeight / 100).floor().clamp(4, 9);
            
            // Only update if count has changed to avoid rebuild loops
            if (provider.itemCount != count) {
              Future.microtask(() => provider.updateItemCount(count));
            }

            return Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF1E1E2C), Color(0xFF2D2D44)],
                ),
              ),
              child: Column(
                children: [
                  // --- PREMIUM HEADER ---
                  Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.08),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _ScoreDisplay(label: "SCORE", value: "${provider.score}", color: Colors.greenAccent),
                            _ScoreDisplay(label: "BEST", value: "${provider.highScore}", color: Colors.orangeAccent),
                          ],
                        ),
                      ),
                    ),
                  ),
                  
                  // --- GAME GRID ---
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10.0),
                      child: Row(
                        children: [
                          Expanded(child: _buildItemColumn(provider, true)),
                          Container(
                            width: 1, 
                            color: Colors.white10, 
                            margin: const EdgeInsets.symmetric(vertical: 20, horizontal: 8)
                          ),
                          Expanded(child: _buildItemColumn(provider, false)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildItemColumn(WordGameProvider provider, bool isLeft) {
    final items = isLeft ? provider.leftColumn : provider.rightColumn;
    return Column(
      children: List.generate(items.length, (index) {
        final item = items[index];
        return Expanded(
          child: LottieButton(
            text: item.text,
            isSelected: (isLeft ? provider.selectedLeft : provider.selectedRight) == index,
            isMatched: item.isMatched,
            onTap: () => isLeft ? provider.selectLeft(index) : provider.selectRight(index),
          ),
        );
      }),
    );
  }
}

class _ScoreDisplay extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _ScoreDisplay({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 10, letterSpacing: 1.5, fontWeight: FontWeight.bold),
        ),
        Text(
          value,
          style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w900, shadows: [
            Shadow(color: color.withOpacity(0.3), blurRadius: 10),
          ]),
        ),
      ],
    );
  }
}
