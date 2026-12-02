import 'package:flutter/material.dart';

typedef ServiceIconStyle = ({IconData icon, Color start, Color end});

abstract final class ServiceIconResolver {
  static ServiceIconStyle resolve(String service, {String? module}) {
    final name = '${service.toLowerCase()} ${module ?? ''}';
    if (RegExp(r'scout|mediary|jellyfin|plex|emby|movie|影视|巡影')
        .hasMatch(name)) {
      return (
        icon: Icons.movie_rounded,
        start: const Color(0xFF7C3AED),
        end: const Color(0xFFDB2777)
      );
    }
    if (RegExp(r'alist|cloud|nextcloud|网盘').hasMatch(name)) {
      return (
        icon: Icons.cloud_rounded,
        start: const Color(0xFF0284C7),
        end: const Color(0xFF38BDF8)
      );
    }
    if (RegExp(r'qbittorrent|torrent|transmission|download|aria2|下载')
        .hasMatch(name)) {
      return (
        icon: Icons.download_rounded,
        start: const Color(0xFF059669),
        end: const Color(0xFF34D399)
      );
    }
    if (RegExp(r'nginx|gateway|proxy|caddy|traefik|网关').hasMatch(name)) {
      return (
        icon: Icons.router_rounded,
        start: const Color(0xFF16A34A),
        end: const Color(0xFF4ADE80)
      );
    }
    if (RegExp(r'grafana|prometheus|monitor|监控').hasMatch(name)) {
      return (
        icon: Icons.analytics_rounded,
        start: const Color(0xFFEA580C),
        end: const Color(0xFFFB923C)
      );
    }
    if (RegExp(r'homepage|dashboard|heimdall|导航').hasMatch(name)) {
      return (
        icon: Icons.space_dashboard_rounded,
        start: const Color(0xFF4F46E5),
        end: const Color(0xFF818CF8)
      );
    }
    final hash =
        name.codeUnits.fold(0, (hash, char) => (hash * 31 + char) & 0x7fffffff);
    const palettes = [
      (start: Color(0xFF335BD0), end: Color(0xFF41AFD0)),
      (start: Color(0xFF5B37CB), end: Color(0xFFA783F2)),
      (start: Color(0xFFBD3D57), end: Color(0xFFF68274)),
      (start: Color(0xFF147D83), end: Color(0xFF3ABBAB)),
      (start: Color(0xFF54657F), end: Color(0xFF8A9AB4)),
    ];
    final palette = palettes[hash % palettes.length];
    return (
      icon: Icons.widgets_rounded,
      start: palette.start,
      end: palette.end
    );
  }
}

class ServiceIcon extends StatelessWidget {
  const ServiceIcon(this.style, {super.key, this.size = 48});
  final ServiceIconStyle style;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [style.start, style.end],
          ),
          border: Border.all(color: const Color(0x32FFFFFF)),
          boxShadow: [
            BoxShadow(
                color: style.start.withValues(alpha: .26),
                blurRadius: 10,
                offset: const Offset(0, 4)),
          ],
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x29FFFFFF), Color(0x00FFFFFF)],
            stops: [0, .42],
          ),
        ),
        child: Icon(style.icon, size: size * .5, color: Colors.white),
      );
}
