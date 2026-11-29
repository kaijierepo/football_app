import 'package:flutter/material.dart';

/// Shared formatting + small widgets used across pages.

const Color green = Color(0xFF0B7D69);
const Color orange = Color(0xFFD96B3B);
const Color gold = Color(0xFFD9A128);
const Color red = Color(0xFFC0392B);
const Color muted = Color(0xFF66736F);

const Map<String, String> marketLabel = {
  'wdw': '胜平负',
  'handicap': '让球胜平负',
  'half_full': '半全场胜平负',
  'half_wdw': '半场胜平负',
  'correct_score': '比分',
  'total_goals': '总进球数',
  'over_under': '大小球',
};

/// Short market names for chips in grouped views.
const Map<String, String> marketShort = {
  'wdw': '胜平负',
  'handicap': '让球',
  'half_full': '半全场',
  'half_wdw': '半场',
  'correct_score': '比分',
  'total_goals': '进球',
  'over_under': '大小球',
};

/// Distinct accent per market so grouped plans are scannable at a glance.
Color marketColor(String market) => switch (market) {
  'wdw' => gold,
  'handicap' => const Color(0xFF6C5CE7),
  'half_full' => const Color(0xFF0E7490),
  'half_wdw' => const Color(0xFF8E44AD),
  'correct_score' => orange,
  'total_goals' => green,
  'over_under' => const Color(0xFF2D6CDF),
  _ => muted,
};

/// Thin colored tag: [marketShort] on the market's accent background.
class MarketTag extends StatelessWidget {
  const MarketTag(this.market, {super.key});

  final String market;

  @override
  Widget build(BuildContext context) {
    final color = marketColor(market);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        marketShort[market] ?? market,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

const Map<String, String> pickLabel = {
  'home': '主胜',
  'draw': '平局',
  'away': '客胜',
  'over': '大',
  'under': '小',
  'other_home': '胜其他',
  'other_draw': '平其他',
  'other_away': '负其他',
  // 半全场胜平负：前半半场、后半全场（h主/d平/a客）
  'hh': '胜胜',
  'hd': '胜平',
  'ha': '胜负',
  'dh': '平胜',
  'dd': '平平',
  'da': '平负',
  'ah': '负胜',
  'ad': '负平',
  'aa': '负负',
};

String pct(double v) => '${(v * 100).toStringAsFixed(1)}%';

String lineText(dynamic line) {
  if (line == null) return '';
  final n = double.tryParse(line.toString()) ?? 0;
  if (n == 0) return '平手盘';
  return n > 0 ? '主队受让${_fmtNum(n)}球' : '主队让${_fmtNum(-n)}球';
}

String _fmtNum(double n) =>
    n == n.roundToDouble() ? n.toInt().toString() : n.toString();

/// Concise handicap line, e.g. "+1" / "-1" / "0" (让球 sign style).
String lineShort(dynamic line) {
  if (line == null) return '';
  final s = line.toString().trim();
  if (s.isEmpty) return '';
  final n = double.tryParse(s) ?? 0;
  if (n == 0) return '0';
  return n > 0 ? '+${_fmtNum(n)}' : _fmtNum(n);
}

/// The bet selection itself (主胜 / 2球 / 胜胜 …), ignoring the free-text
/// `label` that LLM plans store their 说明 in.
String selectionLabel(String market, String pick, [dynamic line]) {
  switch (market) {
    case 'correct_score':
      // 选项本身就是比分（2-1），说明标签里已有「比分」，不再重复。
      return pickLabel[pick] ?? pick;
    case 'total_goals':
      return pick == '7+' ? '7+球' : '$pick球';
    case 'over_under':
      return pick == 'over' ? '大 2.5 球' : '小 2.5 球';
    case 'half_full':
      return pickLabel[pick] ?? pick;
    case 'handicap':
      final text = lineText(line);
      return '${pickLabel[pick] ?? pick}${text.isEmpty ? '' : '（$text）'}';
    default:
      return pickLabel[pick] ?? pick;
  }
}

/// The free-text 说明 an LLM plan stores in `label`; empty for plain picks.
String legReason(String market, String pick, String label) {
  final text = label.trim();
  if (text.isEmpty || text == pick) return '';
  // 旧方案把比分选项存成「比分 2-1」，和选项本身重复，不算说明。
  if (market == 'correct_score' && text == '比分 $pick') return '';
  if (text == selectionLabel(market, pick)) return '';
  if (text == (pickLabel[pick] ?? '')) return '';
  return text;
}

/// Human label for a leg's pick given its market.
String legPickLabel(String market, String pick, String label) {
  if (market == 'correct_score') {
    return pickLabel[pick] ?? pick;
  }
  if (market == 'total_goals') {
    return pick == '7+' ? '7+球' : '$pick球';
  }
  if (market == 'over_under') {
    return pick == 'over' ? '大 2.5 球' : '小 2.5 球';
  }
  if (market == 'half_full') {
    return pickLabel[pick] ?? pick;
  }
  if (label.isNotEmpty) return label;
  return pickLabel[pick] ?? pick;
}

class VerdictBadge extends StatelessWidget {
  const VerdictBadge(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    Color color;
    Color bg;
    switch (text) {
      case 'hit':
      case 'won':
      case '已命中':
      case '已中奖':
        color = green;
        bg = const Color(0xFFE1F2EC);
        break;
      case 'miss':
      case 'lost':
      case '未命中':
        color = red;
        bg = const Color(0xFFFBE5E1);
        break;
      default:
        color = muted;
        bg = const Color(0xFFEEF1EE);
    }
    final label = switch (text) {
      'hit' || 'won' => '命中',
      'miss' || 'lost' => '未中',
      'pending' || '待开奖' => '待开奖',
      _ => text.isEmpty ? '待开奖' : text,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class StatPill extends StatelessWidget {
  const StatPill(this.label, this.hits, this.n, {super.key});

  final String label;
  final int hits;
  final int n;

  @override
  Widget build(BuildContext context) {
    final rate = n == 0 ? null : (hits / n * 100).round();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFD8E1D7)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(color: muted, fontSize: 12)),
          const SizedBox(width: 6),
          Text(
            '$hits/$n',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: (rate != null && rate >= 50) ? green : red,
            ),
          ),
          if (rate != null)
            Text(' $rate%', style: const TextStyle(color: muted, fontSize: 12)),
        ],
      ),
    );
  }
}

class EmptyBox extends StatelessWidget {
  const EmptyBox(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Center(
      child: Text(text, style: const TextStyle(color: muted)),
    ),
  );
}
