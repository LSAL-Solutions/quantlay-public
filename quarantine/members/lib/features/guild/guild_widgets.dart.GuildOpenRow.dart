// Cut from lib/features/guild/guild_widgets.dart on 2026-09-24 (stale-code quarantine).
// Symbols: GuildOpenRow.
// Why stale: No caller.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/features/guild/guild_widgets.dart lines 254-296 (GuildOpenRow) ----
class GuildOpenRow extends StatelessWidget {
  const GuildOpenRow({
    super.key,
    required this.title,
    required this.caption,
    required this.onTap,
  });
  final String title, caption;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(height: 1),
      Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      GuildLabel(caption),
                      Text(title, style: context.qlText.titleLarge),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                const Icon(Icons.north_east, size: 22),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}
