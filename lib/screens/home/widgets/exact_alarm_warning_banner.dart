import 'package:flutter/material.dart';

import '../../../core/app_theme_tokens.dart';
import '../../../core/locale_text.dart';

/// Home warning while Android's "Alarms & reminders" permission is off.
/// Without it every reminder is armed inexact, and Doze can deliver the
/// "10 minutes before jamaat" alert after the jamaat has already started.
class ExactAlarmWarningBanner extends StatelessWidget {
  const ExactAlarmWarningBanner({super.key, required this.onAllow});

  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final background = isDarkMode
        ? const Color(0xFF2B2117)
        : AppColors.warningSoft;
    final border = isDarkMode
        ? const Color(0xFF5A4330)
        : AppColors.warningBorder;
    final bodyColor = isDarkMode
        ? Colors.white.withValues(alpha: 0.8)
        : AppColors.textSecondary;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.alarm_off,
                color: AppColors.warningAccent,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(
                        bn: 'জামাতের রিমাইন্ডার দেরিতে আসতে পারে',
                        en: 'Jamaat reminders may arrive late',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: AppColors.warningAccent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.tr(
                        bn: '"অ্যালার্ম ও রিমাইন্ডার" অনুমতি বন্ধ আছে। এটি ছাড়া '
                            'ফোন রিমাইন্ডার কয়েক মিনিট পিছিয়ে দিতে পারে, ফলে '
                            'জামাত শুরু হওয়ার পরে নোটিফিকেশন আসতে পারে।',
                        en: 'The "Alarms & reminders" permission is off. '
                            'Without it the phone can delay reminders by '
                            'several minutes, so they may arrive after the '
                            'jamaat has started.',
                      ),
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: bodyColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: onAllow,
              icon: const Icon(Icons.alarm_on, size: 18),
              label: Text(
                context.tr(bn: 'অনুমতি দিন', en: 'Allow'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
