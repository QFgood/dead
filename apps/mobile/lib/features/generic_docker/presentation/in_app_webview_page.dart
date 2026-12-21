import 'package:dockdesk/core/widgets/dock_button.dart';
import 'package:flutter/foundation.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/network/network_exceptions.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';

void openWebPanel(BuildContext context, String title, String url,
    {required bool mock}) {
  Navigator.of(context).push(CupertinoPageRoute<void>(
      builder: (context) =>
          InAppWebViewPage(title: title, url: url, mock: mock)));
}

class InAppWebViewPage extends StatefulWidget {
  const InAppWebViewPage(
      {super.key, required this.title, required this.url, this.mock = false});
  final String title, url;
  final bool mock;

  @override
  State<InAppWebViewPage> createState() => _InAppWebViewPageState();
}

class _InAppWebViewPageState extends State<InAppWebViewPage> {
  WebViewController? _controller;
  Uri? _uri;
  bool _loading = false;
  String? _error;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _uri = webUri(widget.url);
    if (_uri == null) {
      _error = '访问地址无效。';
    } else if (!widget.mock &&
        !kIsWeb &&
        [TargetPlatform.android, TargetPlatform.iOS]
            .contains(defaultTargetPlatform) &&
        WebViewPlatform.instance != null) {
      _controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(NavigationDelegate(
          onNavigationRequest: (request) => webUri(request.url) == null
              ? NavigationDecision.prevent
              : NavigationDecision.navigate,
          onPageStarted: (_) {
            if (mounted) {
              setState(() {
                _loading = true;
                _error = null;
              });
            }
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (mounted && error.isForMainFrame != false) {
              setState(() {
                _loading = false;
                _error = '页面加载失败，请检查地址与网络。';
              });
            }
          },
        ))
        ..loadRequest(_uri!);
    }
  }

  Future<void> _external() async {
    if (widget.mock) {
      await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('外部浏览器'),
                content: SelectableText(widget.url),
                actions: [
                  DockTextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('关闭'))
                ],
              ));
      return;
    }
    final current = await _controller?.currentUrl();
    final uri = webUri(current ?? widget.url);
    if (uri == null ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) showMessage(context, '无法打开外部浏览器。');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            leading: dockBackAction(context),
            title: Text(widget.title, overflow: TextOverflow.ellipsis),
            actions: [
              AppBarAction(
                  tooltip: '后退',
                  onPressed: widget.mock
                      ? (_page == 0 ? null : () => setState(() => _page = 0))
                      : () => _controller?.goBack(),
                  icon: const Icon(Icons.arrow_back_ios_new, size: 16)),
              const SizedBox(width: 6),
              AppBarAction(
                  tooltip: '前进',
                  onPressed: widget.mock
                      ? (_page == 1 ? null : () => setState(() => _page = 1))
                      : () => _controller?.goForward(),
                  icon: const Icon(Icons.arrow_forward_ios, size: 16)),
              const SizedBox(width: 6),
              AppBarAction(
                  tooltip: '刷新网页',
                  onPressed: widget.mock
                      ? () => showMessage(context, '已刷新模拟面板')
                      : () => _controller?.reload(),
                  icon: const Icon(Icons.refresh)),
              const SizedBox(width: 6),
              AppBarAction(
                  tooltip: '外部浏览器打开',
                  onPressed: _external,
                  icon: const Icon(Icons.open_in_new)),
            ]),
        body: Column(children: [
          if (_loading) const LinearProgressIndicator(),
          Expanded(
              child: _error != null
                  ? Center(child: Text(_error!))
                  : widget.mock
                      ? ListView(padding: const EdgeInsets.all(16), children: [
                          Card(
                              child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      AppGlyph(Icons.language,
                                          AppColors.of(context).primary),
                                      const SizedBox(height: 12),
                                      Text(_page == 0 ? '模拟 Web 面板' : '模拟服务详情',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge),
                                      SelectableText(widget.url),
                                      if (_page == 0)
                                        DockTextButton(
                                            onPressed: () =>
                                                setState(() => _page = 1),
                                            child: const Text('查看服务详情')),
                                    ],
                                  ))),
                        ])
                      : _controller != null
                          ? WebViewWidget(controller: _controller!)
                          : Center(
                              child: DockTextButton(
                                  onPressed: _external,
                                  child: const Text('在浏览器中打开')))),
        ]),
      );
}
