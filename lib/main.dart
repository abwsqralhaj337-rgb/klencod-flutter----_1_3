import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BilQuranNahyaApp());
}

class AppTheme {
  static const Color background = Color(0xFF0B1914);
  static const Color surface = Color(0xFF12261F);
  static const Color surfaceAlt = Color(0xFF19332A);
  static const Color border = Color(0xFF264D3F);
  static const Color primary = Color(0xFF10B981);
  static const Color gold = Color(0xFFD4AF37);
  static const Color warning = Color(0xFFF59E0B);
  static const Color textPrimary = Color(0xFFF3F6F4);
  static const Color textMuted = Color(0xFF9EB3AA);

  static ThemeData get dark => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: background,
        colorScheme: const ColorScheme.dark(
          primary: primary,
          secondary: gold,
          surface: surface,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: surface,
          foregroundColor: textPrimary,
          elevation: 0,
          centerTitle: true,
        ),
        cardTheme: CardThemeData(
          color: surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: border, width: 1),
          ),
        ),
      );
}

enum SurahStatus { notStarted, inProgress, completed }

class SurahItem {
  final int number;
  final String name;
  final int verses;
  SurahStatus status;

  SurahItem({
    required this.number,
    required this.name,
    required this.verses,
    this.status = SurahStatus.notStarted,
  });

  Map<String, dynamic> toJson() => {
        'number': number,
        'status': status.index,
      };
}

class BilQuranNahyaApp extends StatelessWidget {
  const BilQuranNahyaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'بِالْقُرْآنِ نَحْيَا',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const HifzHomeScreen(),
    );
  }
}

class HifzHomeScreen extends StatefulWidget {
  const HifzHomeScreen({super.key});

  @override
  State<HifzHomeScreen> createState() => _HifzHomeScreenState();
}

class _HifzHomeScreenState extends State<HifzHomeScreen> {
  static const String _storageKey = 'bil_quran_nahya_hifz_v1';

  int _tabIndex = 0;
  DateTime _startDate = DateTime.now();
  int _planDays = 365; // خطة سنوية افتراضية للحفظ
  double _dailyRevisionJuz = 1.0; // ورد المراجعة اليومي بالأجزاء
  bool _todayHifzDone = false;
  bool _todayRevisionDone = false;
  int _streakDays = 0;
  String _lastCheckDate = '';

  String _searchQuery = '';
  int _statusFilter = -1; // -1: الكل، 0: لم تبدأ، 1: قيد الحفظ، 2: مكتملة

  late List<SurahItem> _surahs;

  @override
  void initState() {
    super.initState();
    _surahs = _buildAll114Surahs();
    _loadState();
  }

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null) return;

    final map = jsonDecode(raw) as Map<String, dynamic>;
    final startMillis = map['startDate'] as int?;
    final days = map['planDays'] as int?;
    final revJuz = (map['dailyRevisionJuz'] as num?)?.toDouble();
    final streak = map['streakDays'] as int?;
    final savedDate = map['lastCheckDate'] as String? ?? '';
    final hifzDone = map['todayHifzDone'] as bool? ?? false;
    final revDone = map['todayRevisionDone'] as bool? ?? false;
    final list = map['surahs'] as List<dynamic>? ?? [];

    final statusMap = <int, int>{};
    for (final item in list) {
      if (item is Map<String, dynamic>) {
        final n = item['number'] as int?;
        final s = item['status'] as int?;
        if (n != null && s != null && s >= 0 && s < SurahStatus.values.length) {
          statusMap[n] = s;
        }
      }
    }

    final isToday = savedDate == _todayKey();

    setState(() {
      if (startMillis != null) {
        _startDate = DateTime.fromMillisecondsSinceEpoch(startMillis);
      }
      if (days != null) _planDays = days.clamp(90, 1460);
      if (revJuz != null) _dailyRevisionJuz = revJuz.clamp(0.25, 5.0);
      _streakDays = streak ?? 0;
      _lastCheckDate = savedDate;
      _todayHifzDone = isToday ? hifzDone : false;
      _todayRevisionDone = isToday ? revDone : false;

      for (final s in _surahs) {
        final idx = statusMap[s.number];
        if (idx != null) s.status = SurahStatus.values[idx];
      }
    });
  }

  Future<void> _saveState() async {
    final prefs = await SharedPreferences.getInstance();
    final payload = {
      'startDate': _startDate.millisecondsSinceEpoch,
      'planDays': _planDays,
      'dailyRevisionJuz': _dailyRevisionJuz,
      'streakDays': _streakDays,
      'lastCheckDate': _lastCheckDate,
      'todayHifzDone': _todayHifzDone,
      'todayRevisionDone': _todayRevisionDone,
      'surahs': _surahs.map((s) => s.toJson()).toList(),
    };
    await prefs.setString(_storageKey, jsonEncode(payload));
  }

  DateTime get _endDate => _startDate.add(Duration(days: _planDays));

  double get _dailyPagesRequired => 604.0 / _planDays;

  int get _completedSurahs =>
      _surahs.where((s) => s.status == SurahStatus.completed).length;

  int get _inProgressSurahs =>
      _surahs.where((s) => s.status == SurahStatus.inProgress).length;

  int get _memorizedVerses => _surahs
      .where((s) => s.status == SurahStatus.completed)
      .fold(0, (sum, s) => sum + s.verses);

  double get _overallProgress => _memorizedVerses / 6236.0;

  String _formatDate(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}/$m/$day';
  }

  (DateTime, DateTime) _surahSchedule(int surahNumber) {
    int versesBefore = 0;
    int surahVerses = 0;
    for (final s in _surahs) {
      if (s.number < surahNumber) {
        versesBefore += s.verses;
      } else if (s.number == surahNumber) {
        surahVerses = s.verses;
        break;
      }
    }
    final startOffset = ((versesBefore / 6236.0) * _planDays).floor();
    final endOffset =
        (((versesBefore + surahVerses) / 6236.0) * _planDays).ceil();
    return (
      _startDate.add(Duration(days: startOffset)),
      _startDate.add(Duration(days: endOffset)),
    );
  }

  void _toggleDailyTask({required bool isHifz}) {
    HapticFeedback.selectionClick();
    final wasBothDone = _todayHifzDone && _todayRevisionDone;
    setState(() {
      if (isHifz) {
        _todayHifzDone = !_todayHifzDone;
      } else {
        _todayRevisionDone = !_todayRevisionDone;
      }
      final nowBothDone = _todayHifzDone && _todayRevisionDone;
      if (nowBothDone && !wasBothDone && _lastCheckDate != _todayKey()) {
        _streakDays += 1;
        _lastCheckDate = _todayKey();
      }
    });
    _saveState();
  }

  void _cycleSurahStatus(SurahItem surah) {
    HapticFeedback.lightImpact();
    setState(() {
      final next = (surah.status.index + 1) % SurahStatus.values.length;
      surah.status = SurahStatus.values[next];
    });
    _saveState();
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _startDate = picked);
      _saveState();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.menu_book_rounded, color: AppTheme.gold),
            SizedBox(width: 8),
            Text(
              'بِالْقُرْآنِ نَحْيَا',
              style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5),
            ),
          ],
        ),
      ),
      body: _tabIndex == 0 ? _buildPlanTab() : _buildSurahIndexTab(),
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppTheme.surface,
        indicatorColor: AppTheme.primary.withValues(alpha: 0.2),
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.track_changes_outlined),
            selectedIcon: Icon(Icons.track_changes, color: AppTheme.primary),
            label: 'خُطَّةُ الْحِفْظِ',
          ),
          NavigationDestination(
            icon: Icon(Icons.format_list_numbered_rtl),
            selectedIcon:
                Icon(Icons.format_list_numbered_rtl, color: AppTheme.primary),
            label: 'فِهْرِسُ السُّوَرِ',
          ),
        ],
      ),
    );
  }

  Widget _buildPlanTab() {
    final pct = (_overallProgress * 100).toStringAsFixed(1);
    final pagesPerDay = _dailyPagesRequired.toStringAsFixed(2);
    final linesPerDay = (_dailyPagesRequired * 15).round();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'إِنْجَازُ الْحِفْظِ الْعَامُّ',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.gold.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.gold),
                      ),
                      child: Text(
                        '$pct%',
                        style: const TextStyle(
                          color: AppTheme.gold,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: _overallProgress,
                    minHeight: 10,
                    backgroundColor: AppTheme.surfaceAlt,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'السُّوَرُ الْمُكْتَمِلَةُ: $_completedSurahs مِنْ ١١٤  •  قَيْدُ الْحِفْظِ: $_inProgressSurahs',
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  'الْآيَاتُ الْمَحْفُوظَةُ: $_memorizedVerses مِنْ ٦٢٣٦ آيَةً  •  الْمُوَاظَبَةُ: $_streakDays يَوْمًا',
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'وِرْدُ الْيَوْمِ (حِفْظٌ وَمُرَاجَعَةٌ)',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.gold,
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: AppTheme.primary,
                  value: _todayHifzDone,
                  onChanged: (_) => _toggleDailyTask(isHifz: true),
                  title: Text('وِرْدُ الْحِفْظِ الْجَدِيدِ ($pagesPerDay صَفْحَةً ≈ $linesPerDay سَطْرًا)'),
                  subtitle: const Text('تَكْرَارٌ وَتَرْكِيزٌ وَرَبْطٌ بِالْآيَةِ السَّابِقَةِ'),
                ),
                const Divider(color: AppTheme.border),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: AppTheme.primary,
                  value: _todayRevisionDone,
                  onChanged: (_) => _toggleDailyTask(isHifz: false),
                  title: Text(
                      'وِرْدُ الْمُرَاجَعَةِ الْيَوْمِيَّةِ (${_dailyRevisionJuz.toStringAsFixed(2)} جُزْءٍ)'),
                  subtitle: const Text('تَثْبِيتُ الْمَحْفُوظِ السَّابِقِ لِعَدَمِ التَّفَلُّتِ'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'إِعْدَادَاتُ الْإِطَارِ الزَّمَنِيِّ لِلْخَتْمَةِ',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickStartDate,
                        icon: const Icon(Icons.calendar_today, size: 18),
                        label: Text('الْبِدَايَةُ: ${_formatDate(_startDate)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            vertical: 10, horizontal: 12),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceAlt,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'الْخَتْمُ: ${_formatDate(_endDate)}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text('مُدَّةُ الْخُطَّةِ: $_planDays يَوْمًا (${(_planDays / 30).toStringAsFixed(1)} شَهْرًا)'),
                Slider(
                  value: _planDays.toDouble(),
                  min: 180,
                  max: 1095,
                  divisions: 61,
                  activeColor: AppTheme.primary,
                  onChanged: (v) {
                    setState(() => _planDays = v.round());
                    _saveState();
                  },
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    _presetChip('سَنَةٌ وَاحِدَةٌ (٣٦٥)', 365),
                    _presetChip('سَنَتَانِ (٧٣٠)', 730),
                    _presetChip('١٠ أَشْهُرٍ (٣٠٠)', 300),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                    'مِقْدَارُ الْمُرَاجَعَةِ الْيَوْمِيَّةِ: ${_dailyRevisionJuz.toStringAsFixed(2)} جُزْءٍ'),
                Slider(
                  value: _dailyRevisionJuz,
                  min: 0.25,
                  max: 3.0,
                  divisions: 11,
                  activeColor: AppTheme.gold,
                  onChanged: (v) {
                    setState(() => _dailyRevisionJuz = v);
                    _saveState();
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _presetChip(String label, int days) {
    final selected = _planDays == days;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      selectedColor: AppTheme.primary.withValues(alpha: 0.25),
      onSelected: (_) {
        setState(() => _planDays = days);
        _saveState();
      },
    );
  }

  Widget _buildSurahIndexTab() {
    final filtered = _surahs.where((s) {
      if (_statusFilter != -1 && s.status.index != _statusFilter) return false;
      final q = _searchQuery.trim();
      if (q.isEmpty) return true;
      return s.name.contains(q) || s.number.toString() == q;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'ابْحَثْ بِاسْمِ السُّورَةِ أَوْ رَقْمِهَا (١ - ١١٤)...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: AppTheme.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppTheme.border),
              ),
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              _filterChip('الْكُلُّ (١١٤)', -1),
              const SizedBox(width: 6),
              _filterChip('لَمْ تَبْدَأْ', 0),
              const SizedBox(width: 6),
              _filterChip('قَيْدُ الْحِفْظِ', 1),
              const SizedBox(width: 6),
              _filterChip('مُكْتَمِلَةٌ', 2),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final surah = filtered[index];
              final (sStart, sEnd) = _surahSchedule(surah.number);
              final (label, color) = _statusMeta(surah.status);

              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.surfaceAlt,
                    foregroundColor: AppTheme.gold,
                    child: Text(
                      '${surah.number}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  title: Text(
                    'سُورَةُ ${surah.name}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    'الْآيَاتُ: ${surah.verses}  •  مِنْ ${_formatDate(sStart)} إِلَى ${_formatDate(sEnd)}',
                    style:
                        const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                  ),
                  trailing: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => _cycleSurahStatus(surah),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: color),
                      ),
                      child: Text(
                        label,
                        style: TextStyle(
                          color: color,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _filterChip(String title, int value) {
    return ChoiceChip(
      label: Text(title, style: const TextStyle(fontSize: 12)),
      selected: _statusFilter == value,
      selectedColor: AppTheme.primary.withValues(alpha: 0.25),
      onSelected: (_) => setState(() => _statusFilter = value),
    );
  }

  (String, Color) _statusMeta(SurahStatus status) {
    switch (status) {
      case SurahStatus.notStarted:
        return ('لَمْ تَبْدَأْ', AppTheme.textMuted);
      case SurahStatus.inProgress:
        return ('قَيْدُ الْحِفْظِ', AppTheme.warning);
      case SurahStatus.completed:
        return ('مُكْتَمِلَةٌ ✓', AppTheme.primary);
    }
  }
}

List<SurahItem> _buildAll114Surahs() {
  const data = [
    ['الْفَاتِحَةِ', 7], ['الْبَقَرَةِ', 286], ['آلِ عِمْرَانَ', 200], ['النِّسَاءِ', 176],
    ['الْمَائِدَةِ', 120], ['الْأَنْعَامِ', 165], ['الْأَعْرَافِ', 206], ['الْأَنْفَالِ', 75],
    ['التَّوْبَةِ', 129], ['يُونُسَ', 109], ['هُودٍ', 123], ['يُوسُفَ', 111],
    ['الرَّعْدِ', 43], ['إِبْرَاهِيمَ', 52], ['الْحِجْرِ', 99], ['النَّحْلِ', 128],
    ['الْإِسْرَاءِ', 111], ['الْكَهْفِ', 110], ['مَرْيَمَ', 98], ['طَهَ', 135],
    ['الْأَنْبِيَاءِ', 112], ['الْحَجِّ', 78], ['الْمُؤْمِنُونَ', 118], ['النُّورِ', 64],
    ['الْفُرْقَانِ', 77], ['الشُّعَرَاءِ', 227], ['النَّمْلِ', 93], ['الْقَصَصِ', 88],
    ['الْعَنْكَبُوتِ', 69], ['الرُّومِ', 60], ['لُقْمَانَ', 34], ['السَّجْدَةِ', 30],
    ['الْأَحْزَابِ', 73], ['سَبَإٍ', 54], ['فَاطِرٍ', 45], ['يس', 83],
    ['الصَّافَّاتِ', 182], ['ص', 88], ['الزُّمَرِ', 75], ['غَافِرٍ', 85],
    ['فُصِّلَتْ', 54], ['الشُّورَى', 53], ['الزُّخْرُفِ', 89], ['الدُّخَانِ', 59],
    ['الْجَاثِيَةِ', 37], ['الْأَحْقَافِ', 35], ['مُحَمَّدٍ', 38], ['الْفَتْحِ', 29],
    ['الْحُجُرَاتِ', 18], ['ق', 45], ['الذَّارِيَاتِ', 60], ['الطُّورِ', 49],
    ['النَّجْمِ', 62], ['الْقَمَرِ', 55], ['الرَّحْمَنِ', 78], ['الْوَاقِعَةِ', 96],
    ['الْحَدِيدِ', 29], ['الْمُجَادَلَةِ', 22], ['الْحَشْرِ', 24], ['الْمُمْتَحَنَةِ', 13],
    ['الصَّفِّ', 14], ['الْجُمُعَةِ', 11], ['الْمُنَافِقُونَ', 11], ['التَّغَابُنِ', 18],
    ['الطَّلَاقِ', 12], ['التَّحْرِيمِ', 12], ['الْمُلْكِ', 30], ['الْقَلَمِ', 52],
    ['الْحَاقَّةِ', 52], ['الْمَعَارِجِ', 44], ['نُوحٍ', 28], ['الْجِنِّ', 28],
    ['الْمُزَّمِّلِ', 20], ['الْمُدَّثِّرِ', 56], ['الْقِيَامَةِ', 40], ['الْإِنْسَانِ', 31],
    ['الْمُرْسَلَاتِ', 50], ['النَّبَإِ', 40], ['النَّازِعَاتِ', 46], ['عَبَسَ', 42],
    ['التَّكْوِيرِ', 29], ['الِانْفِطَارِ', 19], ['الْمُطَفِّفِينَ', 36], ['الِانْشِقَاقِ', 25],
    ['الْبُرُوجِ', 22], ['الطَّارِقِ', 17], ['الْأَعْلَى', 19], ['الْغَاشِيَةِ', 26],
    ['الْفَجْرِ', 30], ['الْبَلَدِ', 20], ['الشَّمْسِ', 15], ['اللَّيْلِ', 21],
    ['الضُّحَى', 11], ['الشَّرْحِ', 8], ['التِّينِ', 8], ['الْعَلَقِ', 19],
    ['الْقَدْرِ', 5], ['الْبَيِّنَةِ', 8], ['الزَّلْزَلَةِ', 8], ['الْعَادِيَاتِ', 11],
    ['الْقَارِعَةِ', 11], ['التَّكَاثُرِ', 8], ['الْعَصْرِ', 3], ['الْهُمَزَةِ', 9],
    ['الْفِيلِ', 5], ['قُرَيْشٍ', 4], ['الْمَاعُونِ', 7], ['الْكَوْثَرِ', 3],
    ['الْكَافِرُونَ', 6], ['النَّصْرِ', 3], ['الْمَسَدِ', 5], ['الْإِخْلَاصِ', 4],
    ['الْفَلَقِ', 5], ['النَّاسِ', 6],
  ];

  return List.generate(data.length, (i) {
    return SurahItem(
      number: i + 1,
      name: data[i][0] as String,
      verses: data[i][1] as int,
    );
  });
}
