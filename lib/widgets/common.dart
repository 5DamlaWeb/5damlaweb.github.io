import 'package:flutter/material.dart';

/// Uygulama genelinde kullanılan sade, yüksek kontrastlı renk paleti
/// (2-5. referans görsellerdeki koyu orman yeşili + beyaz kart dili).
class AppPalette {
  static const forestDark = Color(0xFF0D351C);
  static const forestMid = Color(0xFF1B5E20);
  static const primaryGreen = Color(0xFF237A3B);
  static const softGreenBg = Color(0xFFEAF5EC);
  static const background = Color(0xFFF4F7F4);
  static const cardBorder = Color(0xFFE3EAE4);
  static const mutedText = Color(0xFF637368);
  static const darkText = Color(0xFF142419);
  static const amber = Color(0xFFD97706);
  static const softAmberBg = Color(0xFFFEF3C7);
  static const red = Color(0xFFC62828);
  static const softRedBg = Color(0xFFFEE2E2);
  static const blue = Color(0xFF1D6FE8);
  static const softBlueBg = Color(0xFFE8F1FD);
}

/// Üstte koyu orman yeşili sade başlık şeridi (banka uygulaması tarzı ferah üst bar).
class ForestHeaderBar extends StatelessWidget {
  const ForestHeaderBar({
    super.key,
    required this.title,
    required this.subtitle,
    required this.badgeText,
    this.leadingAction,
    this.trailingAction,
    this.onTitleTap,
    this.showTitleDropdownIcon = false,
  });

  final String title;
  final String subtitle;
  final String badgeText;
  final Widget? leadingAction;
  final Widget? trailingAction;
  final VoidCallback? onTitleTap;
  final bool showTitleDropdownIcon;

  @override
  Widget build(BuildContext context) {
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            if (showTitleDropdownIcon) ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: Color(0xFFA7F3D0),
                size: 20,
              ),
            ],
          ],
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.80),
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        leadingAction != null ? 8 : 20,
        14,
        14,
        16,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppPalette.forestDark, Color(0xFF144827)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leadingAction != null) ...[
            leadingAction!,
            const SizedBox(width: 4),
          ],
          Expanded(
            child: onTitleTap != null
                ? InkWell(
                    onTap: onTitleTap,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: titleBlock,
                    ),
                  )
                : titleBlock,
          ),
          const SizedBox(width: 8),
          if (badgeText.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                ),
              ),
              child: Text(
                badgeText,
                style: const TextStyle(
                  color: Color(0xFFA7F3D0),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (trailingAction != null) ...[
            const SizedBox(width: 4),
            trailingAction!,
          ],
        ],
      ),
    );
  }
}

/// Referans görsel 2 ve 4'teki ferah KPI istatistik kartı.
class KpiStatCard extends StatelessWidget {
  const KpiStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.subtitle,
    this.valueColor = AppPalette.darkText,
    this.subtitleColor = AppPalette.primaryGreen,
    this.icon,
    this.progress,
    this.progressColor,
  });

  final String label;
  final String value;
  final String subtitle;
  final Color valueColor;
  final Color subtitleColor;
  final IconData? icon;
  final double? progress;
  final Color? progressColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppPalette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: AppPalette.mutedText,
                  ),
                ),
              ),
              if (icon != null)
                Icon(icon, size: 16, color: subtitleColor),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: valueColor,
              height: 1.1,
            ),
          ),
          if (progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress!.clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: const Color(0xFFEDF2EE),
                valueColor: AlwaysStoppedAnimation<Color>(
                  progressColor ?? subtitleColor,
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: subtitleColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// Referans görsel 2 ve 4'teki yatay toprak nemi ilerleme çubuğu + durum rozeti.
class MoistureBarRow extends StatelessWidget {
  const MoistureBarRow({
    super.key,
    required this.label,
    required this.percent,
    required this.fillRatio,
    required this.statusLabel,
    required this.statusColor,
  });

  final String label;
  final double percent;
  final double fillRatio;
  final String statusLabel;
  final Color statusColor;

  @override
  Widget build(BuildContext context) {
    final pctText = percent == percent.roundToDouble()
        ? '%${percent.toInt()}'
        : '%${percent.toStringAsFixed(1)}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppPalette.darkText,
              ),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: fillRatio.clamp(0.05, 1.0),
                minHeight: 7,
                backgroundColor: const Color(0xFFEDF2EE),
                valueColor: AlwaysStoppedAnimation<Color>(statusColor),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 44,
            child: Text(
              pctText,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: AppPalette.darkText,
              ),
            ),
          ),
          const SizedBox(width: 8),
          StatusPill(label: statusLabel, color: statusColor),
        ],
      ),
    );
  }
}

/// Yumuşak arka planlı durum etiketi (`Sulama`, `İdeal`, `Uyarı`, `Kuru!`).
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Referans görsel 5'teki ("Olaylar & Alarmlar") sol renk şeritli olay/uyarı kartı.
class AccentEventCard extends StatelessWidget {
  const AccentEventCard({
    super.key,
    required this.accentColor,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailingText,
  });

  final Color accentColor;
  final IconData icon;
  final String title;
  final String subtitle;
  final String? trailingText;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppPalette.cardBorder),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4.5, color: accentColor),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(icon, size: 19, color: accentColor),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                      color: AppPalette.darkText,
                                    ),
                                  ),
                                ),
                                if (trailingText != null) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    trailingText!,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppPalette.mutedText,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              subtitle,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppPalette.mutedText,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mevcut sistemi değiştirmeden iyileştirme vurgusu yapan bilgi şeridi.
class ExistingSystemBanner extends StatelessWidget {
  const ExistingSystemBanner({
    super.key,
    required this.systemLabel,
    required this.integrationLabel,
  });

  final String systemLabel;
  final String integrationLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppPalette.softGreenBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppPalette.primaryGreen.withValues(alpha: 0.22),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.verified_rounded,
            size: 20,
            color: AppPalette.primaryGreen,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Yeni sistem kurmaya gerek yok — tarlanızdaki mevcut $systemLabel sisteminiz ($integrationLabel) aynen kullanılır.',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppPalette.forestDark,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.trailing,
  });

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: AppPalette.darkText,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Altında ne işe yaradığı kısaca yazan, banka uygulaması tarzı net işlem butonu.
class QuickActionTile extends StatelessWidget {
  const QuickActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.caption,
    required this.onTap,
    this.accentColor = AppPalette.primaryGreen,
  });

  final IconData icon;
  final String title;
  final String caption;
  final VoidCallback? onTap;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppPalette.cardBorder),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: accentColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppPalette.darkText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      caption,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppPalette.mutedText,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarla silme işlemi öncesi zorunlu onay penceresi.
Future<bool> confirmDeleteParcelDialog(
  BuildContext context, {
  required String parcelName,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      icon: const Icon(
        Icons.delete_outline_rounded,
        color: AppPalette.red,
        size: 32,
      ),
      title: const Text(
        'Tarlayı Silmek İstediğinize Emin Misiniz?',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
      ),
      content: Text(
        '"$parcelName" tarlası ve bu tarlaya ait tüm sulama kayıtları kalıcı olarak silinecek. Bu işlem geri alınamaz.',
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 13.5,
          color: AppPalette.mutedText,
          height: 1.4,
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppPalette.red),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Evet, Sil'),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Hesaptan çıkış öncesi onay penceresi.
Future<bool> confirmLogoutDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      icon: const Icon(
        Icons.logout_rounded,
        color: AppPalette.amber,
        size: 30,
      ),
      title: const Text(
        'Çıkış Yapılsın mı?',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
      ),
      content: const Text(
        'Kayıtlı tarlalarınız cihazda saklanmaya devam eder. İstediğiniz zaman tekrar giriş yapabilirsiniz.',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13.5,
          color: AppPalette.mutedText,
          height: 1.4,
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Çıkış Yap'),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Üst bardaki profil ikonuna basınca açılan banka tarzı hesap menüsü.
Future<void> showAccountMenuSheet(
  BuildContext context, {
  required String fullName,
  required String initials,
  required String identifier,
  required int parcelCount,
  VoidCallback? onOpenFieldsHub,
  required Future<void> Function() onLogout,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheetCtx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.black12,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppPalette.softGreenBg,
                  child: Text(
                    initials,
                    style: const TextStyle(
                      color: AppPalette.forestDark,
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fullName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppPalette.darkText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$identifier · $parcelCount tarla',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppPalette.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            if (onOpenFieldsHub != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.grid_view_rounded,
                  color: AppPalette.primaryGreen,
                ),
                title: const Text(
                  'Tüm Tarlalarım',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Tarla listesine dönün veya yeni tarla ekleyin',
                  style: TextStyle(fontSize: 12),
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  onOpenFieldsHub();
                },
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.logout_rounded,
                color: AppPalette.red,
              ),
              title: const Text(
                'Hesaptan Çıkış Yap',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppPalette.red,
                ),
              ),
              subtitle: const Text(
                'Farklı bir kullanıcı hesabıyla giriş yapın',
                style: TextStyle(fontSize: 12),
              ),
              onTap: () async {
                Navigator.of(sheetCtx).pop();
                final ok = await confirmLogoutDialog(context);
                if (ok) await onLogout();
              },
            ),
          ],
        ),
      ),
    ),
  );
}
