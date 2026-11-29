import 'dart:async';

import 'package:flutter/material.dart';

import '../api_client.dart';
import '../models.dart';
import '../widgets.dart';
import 'match_info_page.dart';

/// 模型 tab: every not-started match of today's board, with each configured
/// LLM's picks for 比分 / 胜平负 / 总进球 / 半场胜平负 plus a one-line reason.
class LlmPage extends StatefulWidget {
  const LlmPage({super.key, required this.client});

  final ApiClient client;

  @override
  State<LlmPage> createState() => _LlmPageState();
}

class _LlmPageState extends State<LlmPage> {
  static const List<String> _reviewMarkets = [
    'correct_score',
    'wdw',
    'total_goals',
    'half_wdw',
  ];

  static const Map<String, String> _reviewLabels = {
    'correct_score': '比分',
    'wdw': '胜平负',
    'total_goals': '总进球',
    'half_wdw': '半场',
  };

  static const Map<String, String> _modelNames = {
    'gpt': 'GPT',
    'deepseek': 'DeepSeek',
    'kimi': 'Kimi',
  };

  bool _loading = true;
  String? _error;
  List<Match> _matches = [];
  List<LlmPrediction> _predictions = [];
  List<String> _models = [];
  bool _predicting = false;
  bool _generating = false;
  bool _pollScheduled = false;
  int _pollAttempts = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    // Drop a match from the board the moment it kicks off, without a pull.
    _timer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => _load(silent: true),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
      _pollAttempts = 0;
    }
    try {
      final data = await widget.client.get('/api/llm/review');
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final matches = (data['matches'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Match.fromJson(Map<String, dynamic>.from(e)))
          .where((m) => !m.finished && !m.started)
          .where((m) => m.kickoffTs <= 0 || m.kickoffTs > now)
          .toList();
      final predictions = (data['predictions'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => LlmPrediction.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final models = (data['models'] as List? ?? const [])
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
      final generating = data['generating'] == true;
      if (!mounted) return;
      setState(() {
        _matches = matches;
        _predictions = predictions;
        _models = models;
        _generating = generating;
        _error = null;
      });
      // The server may still be generating; poll so the board fills itself.
      if (generating && predictions.isEmpty) _schedulePoll();
    } catch (e) {
      if (!silent && mounted) setState(() => _error = e.toString());
    } finally {
      if (!silent && mounted) setState(() => _loading = false);
    }
  }

  void _schedulePoll() {
    if (_pollScheduled || _pollAttempts >= 20) return;
    _pollScheduled = true;
    _pollAttempts++;
    Timer(const Duration(seconds: 15), () {
      _pollScheduled = false;
      if (mounted) _load(silent: true);
    });
  }

  Future<void> _triggerPredict() async {
    setState(() => _predicting = true);
    try {
      final data = await widget.client.post('/api/predict/llm');
      final runs = (data['runs'] as List? ?? const [])
          .whereType<Map>()
          .toList();
      final msg = runs
          .map(
            (r) =>
                '${r['model']}: ${r['ok'] == true ? '成功(${r['predictions_n']}预测)' : '失败(${r['error']})'}',
          )
          .join('\n');
      if (mounted) _toast('预测完成\n$msg');
    } catch (e) {
      if (mounted) _toast('触发失败：$e');
    } finally {
      if (mounted) {
        setState(() => _predicting = false);
        await _load();
      }
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg, maxLines: 10)));
  }

  /// matchId -> model -> market -> pick.
  Map<String, Map<String, Map<String, LlmPrediction>>> _byMatchModel() {
    final out = <String, Map<String, Map<String, LlmPrediction>>>{};
    for (final p in _predictions) {
      out
          .putIfAbsent(p.matchId, () => {})
          .putIfAbsent(p.model, () => {})[p.market] = p;
    }
    return out;
  }

  String _modelLabel(String model) =>
      _modelNames[model.toLowerCase()] ?? (model.isEmpty ? '未知模型' : model);

  String _reasonOf(Map<String, LlmPrediction> picks) {
    for (final p in picks.values) {
      if (p.reason.trim().isNotEmpty) return p.reason.trim();
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('加载失败：$_error'),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('重试')),
            ],
          ),
        ),
      );
    }

    final byMatch = _byMatchModel();
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          FilledButton.icon(
            onPressed: _predicting ? null : _triggerPredict,
            icon: _predicting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome),
            label: Text(_predicting ? '预测中…' : '生成模型预测'),
          ),
          const SizedBox(height: 10),
          Text(
            '${_models.isEmpty ? '' : '${_models.length} 个模型 · '}'
            '${_matches.length} 场未开赛。每个模型给出比分、胜平负、总进球和半场胜平负。',
            style: const TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          if (_matches.isEmpty)
            EmptyBox(_generating ? '模型预测生成中…（通常 1–2 分钟）' : '今日暂无未开赛的比赛。')
          else
            for (final m in _matches) _matchCard(m, byMatch[m.matchId] ?? const {}),
        ],
      ),
    );
  }

  Widget _matchCard(
    Match m,
    Map<String, Map<String, LlmPrediction>> byModel,
  ) {
    final meta = [
      if (m.matchNum.isNotEmpty) m.matchNum,
      if (m.league.isNotEmpty) m.league,
      if (m.matchTime.isNotEmpty) m.matchTime,
    ].join(' · ');
    final present = byModel.keys.toList();
    final ordered = <String>[
      ..._models,
      ...present.where((k) => !_models.contains(k)),
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MatchInfoPage(client: widget.client, match: m),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (meta.isNotEmpty)
                Text(
                  meta,
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
              const SizedBox(height: 3),
              Text(
                '${m.homeTeam}  vs  ${m.awayTeam}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 10),
              if (ordered.isEmpty)
                const Text(
                  '暂无模型点评（需先配置 llm_providers，稍后自动生成）。',
                  style: TextStyle(color: muted, fontSize: 12),
                )
              else
                for (final model in ordered) ...[
                  _modelBlock(
                    model,
                    byModel[model] ?? const {},
                  ),
                ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _modelBlock(String model, Map<String, LlmPrediction> picks) {
    final reason = _reasonOf(picks);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F6EF),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.smart_toy, color: green, size: 16),
              const SizedBox(width: 6),
              Text(
                _modelLabel(model),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (picks.isEmpty)
            Text(
              _generating ? '生成中…' : '未生成',
              style: const TextStyle(color: muted, fontSize: 12),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final market in _reviewMarkets)
                  _pickCell(market, picks[market]),
              ],
            ),
          if (reason.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                reason,
                style: const TextStyle(
                  color: Color(0xFF3A4643),
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _pickCell(String market, LlmPrediction? p) {
    final has = p != null && p.pick.isNotEmpty;
    final value = has ? selectionLabel(market, p.pick, null) : '—';
    final prob = (p?.prob != null) ? pct(p!.prob!) : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: has ? Colors.white : Colors.transparent,
        border: Border.all(color: const Color(0xFFE3E8E2)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _reviewLabels[market] ?? market,
            style: const TextStyle(color: muted, fontSize: 10),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: has ? const Color(0xFF1F2A27) : muted,
                ),
              ),
              if (prob.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  prob,
                  style: const TextStyle(color: muted, fontSize: 10),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
