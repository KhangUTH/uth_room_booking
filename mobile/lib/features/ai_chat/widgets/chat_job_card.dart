part of 'chat_turn.dart';

class _JobCard extends StatefulWidget {
  const _JobCard({required this.job, required this.open});
  final TechnicianTask job;
  final Future<void> Function(TechnicianTask) open;
  @override
  State<_JobCard> createState() => _JobCardState();
}

class _JobCardState extends State<_JobCard> {
  Future<void> _open() async {
    try {
      final available = await widget.job.refreshStatus();
      if (!mounted) return;
      if (!available) throw const TechnicianTaskUnavailable();
      await widget.open(widget.job);
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không mở được công việc. Hãy tra cứu lại nhé.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: ChatSurface.ai,
        border: Border.all(color: ChatSurface.aiBorder),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 8,
            children: [
              const Icon(
                Icons.build_outlined,
                color: ChatSurface.action,
                size: 20,
              ),
              Expanded(
                child: Text(
                  job.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: ChatSurface.ink,
                  ),
                ),
              ),
              TaskBadge(label: job.status.label, color: job.status.color),
            ],
          ),
          if (job.location.isNotEmpty)
            Text(
              job.location,
              style: const TextStyle(color: ChatSurface.action),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: _ChatAction(
              compact: true,
              label: 'Xem chi tiết',
              icon: Icons.assignment_outlined,
              onTap: _open,
            ),
          ),
        ],
      ),
    );
  }
}
