import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../state/app_state.dart';
import '../models/gradebook_models.dart';

/// Grade history and audit trail.
///
/// Every entry records what changed, what it changed from and to, which
/// activity or session drove the change, and when.
class AuditLogView extends StatefulWidget {
  final AppStateController state;

  const AuditLogView({Key? key, required this.state}) : super(key: key);

  @override
  State<AuditLogView> createState() => _AuditLogViewState();
}

class _AuditLogViewState extends State<AuditLogView> {
  String _filter = 'All';
  final _searchCtrl = TextEditingController();

  static const _filters = ['All', 'Grade changes', 'Template changes', 'Content'];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _matchesFilter(AuditLogEntry e) {
    switch (_filter) {
      case 'Grade changes':
        return e.category.contains('GRADE') ||
            e.category.contains('HPS') ||
            e.category.contains('ATTENDANCE') ||
            e.category.contains('REMAPPED');
      case 'Template changes':
        return e.category.contains('TEMPLATE') ||
            e.category.contains('FORMULA') ||
            e.category.contains('CATEGORY') ||
            e.category.contains('SCALE');
      case 'Content':
        return e.category.contains('LESSON') ||
            e.category.contains('ACTIVITY') ||
            e.category.contains('ANNOUNCEMENT') ||
            e.category.contains('DISCUSSION');
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.state,
      builder: (context, _) {
        final query = _searchCtrl.text.trim().toLowerCase();
        final entries = widget.state.auditLog.where((e) {
          if (!_matchesFilter(e)) return false;
          if (query.isEmpty) return true;
          return e.description.toLowerCase().contains(query) ||
              e.category.toLowerCase().contains(query) ||
              e.sourceLabel.toLowerCase().contains(query) ||
              e.targetStudent.toLowerCase().contains(query);
        }).toList();

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Complete history of grade updates, template changes and course content, '
                'with the value each change moved from and to.',
                style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF475569)),
              ),
              const SizedBox(height: 4),
              Text(
                'Grade History & Audit Trail',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      style: GoogleFonts.inter(fontSize: 13),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search, size: 18),
                        hintText: 'Search by student, activity or description…',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ..._filters.map((f) => Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text(f, style: GoogleFonts.inter(fontSize: 12)),
                          selected: _filter == f,
                          selectedColor: const Color(0xFFFEF2F2),
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                      )),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Change Ledger (${widget.state.activeSubjectCode})',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            '${entries.length} of ${widget.state.auditLog.length} entries',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF9E0B0F),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (entries.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(40),
                        child: Center(
                          child: Text(
                            widget.state.auditLog.isEmpty
                                ? 'No changes have been recorded yet.'
                                : 'No entries match this filter.',
                            style: GoogleFonts.inter(
                                fontSize: 13, color: const Color(0xFF64748B)),
                          ),
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: entries.length,
                        separatorBuilder: (context, index) =>
                            const Divider(height: 1, color: Color(0xFFE2E8F0)),
                        itemBuilder: (context, index) => _buildAuditItem(entries[index]),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildAuditItem(AuditLogEntry item) {
    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF4F46E5).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  item.category,
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF4F46E5),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                item.timestamp,
                style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  item.status,
                  style: GoogleFonts.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF047857),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            item.description,
            style: GoogleFonts.inter(
              fontSize: 13,
              color: const Color(0xFF1E293B),
              height: 1.4,
            ),
          ),

          // Before → after transition.
          if (item.hasValueChange) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  _valueChip('FROM', item.previousValue.isEmpty ? '—' : item.previousValue,
                      const Color(0xFF991B1B), const Color(0xFFFEF2F2)),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Icon(Icons.arrow_forward, size: 14, color: Color(0xFF64748B)),
                  ),
                  _valueChip('TO', item.newValue.isEmpty ? '—' : item.newValue,
                      const Color(0xFF065F46), const Color(0xFFECFDF5)),
                ],
              ),
            ),
          ],

          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              _meta(Icons.person_outline, 'Actor: ${item.actor}'),
              if (item.targetStudent.isNotEmpty)
                _meta(Icons.school_outlined, 'Student: ${item.targetStudent}'),
              if (item.sourceLabel.isNotEmpty)
                _meta(Icons.link, 'Source: ${item.sourceLabel}'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _valueChip(String label, String value, Color fg, Color bg) {
    return Flexible(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
                fontSize: 8.5, fontWeight: FontWeight.bold, color: const Color(0xFF94A3B8)),
          ),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
            child: Text(
              value,
              style: GoogleFonts.inter(fontSize: 11.5, fontWeight: FontWeight.bold, color: fg),
            ),
          ),
        ],
      ),
    );
  }

  Widget _meta(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: const Color(0xFF94A3B8)),
        const SizedBox(width: 4),
        Text(
          text,
          style: GoogleFonts.inter(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF64748B),
          ),
        ),
      ],
    );
  }
}
