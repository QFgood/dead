import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/network_exceptions.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../data/dockge_client.dart';
import '../data/lan_discovery.dart';
import '../domain/server_node.dart';
import 'auth_controller.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _host = TextEditingController();
  final _port = TextEditingController(text: '5001');
  final _name = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  final _totp = TextEditingController();
  String _scheme = 'http';
  bool _hidden = true, _advanced = false, _busy = false;
  String? _error, _lanTarget;
  (String, String, String)? _lanRejectedEndpoint;

  (String, String, String) get _endpoint =>
      (_scheme, _hostname, _port.text.trim());

  bool get _canLanLogin =>
      _endpoint != _lanRejectedEndpoint &&
      isLanAddress(_hostname) &&
      _user.text.trim().isEmpty &&
      _password.text.isEmpty;
  String? _scanStatus;
  CancelToken? _scan;
  final _discovered = <String, ServerNode>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepare());
  }

  Future<void> _prepare() async {
    if (!mounted || ref.read(authProvider) != null) return;
    final node = await ref.read(lastLoginNodeProvider.future);
    if (!mounted) return;
    if (node != null) {
      if (_host.text.isEmpty) {
        _fill(node, account: node.authMode != NodeAuthMode.lan);
      }
    } else if (_scan == null) {
      await _scanLan();
    }
  }

  void _fill(ServerNode node, {bool account = false}) {
    setState(() {
      _scheme = node.scheme;
      _host.text = node.host;
      _port.text = '${node.port}';
      _name.text = node.name;
      if (account && _user.text.isEmpty) _user.text = node.username;
      _error = null;
    });
  }

  Future<void> _scanLan() async {
    if (_scan != null) return;
    final cancel = CancelToken();
    setState(() {
      _scan = cancel;
      _scanStatus = '正在扫描当前 Wi-Fi…';
      _discovered.clear();
    });
    try {
      final available =
          await ref.read(lanDiscoveryProvider).scan(cancel, (node) {
        if (mounted) setState(() => _discovered[node.baseUrl] = node);
      });
      if (mounted) {
        setState(() {
          _scanStatus = !available
              ? '未找到 Wi-Fi 的局域网 IPv4 地址。'
              : _discovered.isEmpty
                  ? '未发现 Dockge 节点。'
                  : '找到 ${_discovered.length} 个节点';
        });
      }
    } catch (error) {
      if (mounted) setState(() => _scanStatus = '扫描失败 · $error');
    } finally {
      if (mounted) setState(() => _scan = null);
    }
  }

  @override
  void dispose() {
    _scan?.cancel();
    _scroll.dispose();
    for (final controller in [_host, _port, _name, _user, _password, _totp]) {
      controller.dispose();
    }
    super.dispose();
  }

  String get _hostname {
    final host = _host.text.trim();
    return host.startsWith('[') && host.endsWith(']')
        ? host.substring(1, host.length - 1)
        : host;
  }

  String? _validateHost(String? value) {
    final host = _hostname;
    if (host.isEmpty || host.contains(RegExp(r'[\s/?#@]'))) return '请输入 IP 或域名';
    try {
      final uri = Uri(scheme: _scheme, host: host);
      return uri.host.isEmpty ? '请输入有效地址' : null;
    } on FormatException {
      return '请输入有效地址';
    }
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? '请填写此项' : null;

  String? _validateCredentials(String? value) =>
      _canLanLogin ? null : _required(value);

  void _revealLoginForm() {
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          curve: Curves.easeOut, duration: const Duration(milliseconds: 180));
    }
  }

  Future<void> _openDiscovered(ServerNode node) async {
    _fill(node);
    _user.clear();
    _password.clear();
    _totp.clear();
    await _connect(node, lan: true, discovered: true);
  }

  Future<void> _connect(ServerNode node,
      {String? password,
      String? totp,
      bool lan = false,
      bool discovered = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _lanTarget = discovered ? node.id : null;
      _error = null;
    });
    final auth = ref.read(authProvider.notifier);
    try {
      try {
        if (lan) {
          await auth.connectLan(node);
        } else {
          await auth.connect(node, password: password, totp: totp);
        }
      } on TwoFactorRequired {
        if (!mounted) return;
        final code = await showDialog<String>(
            context: context,
            builder: (context) => TotpDialog(isMock: node.isMock));
        if (code == null || !mounted) return;
        await auth.connect(node, password: password, totp: code);
      }
      if (mounted) context.go('/desktop');
    } catch (error) {
      if (mounted) {
        final fallback = error is LanLoginUnavailable;
        if (fallback ||
            (password == null &&
                error is NetworkException &&
                error.status == 401)) {
          _fill(node, account: !lan);
          if (fallback) _lanRejectedEndpoint = _endpoint;
          _revealLoginForm();
        }
        setState(() => _error = NetworkException.describe(error));
        if (fallback) _form.currentState?.validate();
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _lanTarget = null;
        });
      }
    }
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final lan = _canLanLogin;
    _connect(
        ServerNode(
            host: _hostname,
            port: int.parse(_port.text.trim()),
            scheme: _scheme,
            username: _user.text.trim(),
            name: _name.text.trim()),
        password: lan ? null : _password.text,
        totp: _totp.text.isEmpty ? null : _totp.text,
        lan: lan);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final recent = ref.watch(recentNodesProvider).valueOrNull ?? const [];
    final hasSession = ref.watch(authProvider) != null;
    return Scaffold(
      appBar: hasSession ? AppBar(title: const Text('添加节点')) : null,
      body: SafeArea(
          child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.all(16),
                    children: [
                      const SizedBox(height: 18),
                      Center(
                          child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            gradient: const LinearGradient(
                                colors: [Color(0xFF60A5FA), Color(0xFF2154DA)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight)),
                        child: const Icon(Icons.dashboard_rounded,
                            color: Colors.white, size: 36),
                      )),
                      const SizedBox(height: 12),
                      Text('DockDesk',
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      Text('连接你的私有 Docker 服务',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.textSecondary)),
                      const SizedBox(height: 24),
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Form(
                                key: _form,
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      DropdownButtonFormField<String>(
                                          key: ValueKey(_scheme),
                                          initialValue: _scheme,
                                          decoration: const InputDecoration(
                                              labelText: '协议'),
                                          items: const [
                                            DropdownMenuItem(
                                                value: 'http',
                                                child: Text('HTTP')),
                                            DropdownMenuItem(
                                                value: 'https',
                                                child: Text('HTTPS')),
                                          ],
                                          onChanged: _busy
                                              ? null
                                              : (value) => setState(
                                                  () => _scheme = value!)),
                                      const SizedBox(height: 12),
                                      Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                                flex: 3,
                                                child: TextFormField(
                                                    controller: _host,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText:
                                                                'IP / 域名'),
                                                    keyboardType:
                                                        TextInputType.url,
                                                    validator: _validateHost)),
                                            const SizedBox(width: 10),
                                            Expanded(
                                                flex: 2,
                                                child: TextFormField(
                                                    controller: _port,
                                                    decoration:
                                                        const InputDecoration(
                                                            labelText: '端口'),
                                                    keyboardType:
                                                        TextInputType.number,
                                                    inputFormatters: [
                                                      FilteringTextInputFormatter
                                                          .digitsOnly
                                                    ],
                                                    validator: (value) {
                                                      final port = int.tryParse(
                                                          value ?? '');
                                                      return port != null &&
                                                              port > 0 &&
                                                              port <= 65535
                                                          ? null
                                                          : '端口无效';
                                                    })),
                                          ]),
                                      const SizedBox(height: 12),
                                      TextFormField(
                                          controller: _user,
                                          decoration: const InputDecoration(
                                              labelText: '账号'),
                                          autofillHints: const [
                                            AutofillHints.username
                                          ],
                                          validator: _validateCredentials),
                                      const SizedBox(height: 12),
                                      TextFormField(
                                          controller: _password,
                                          obscureText: _hidden,
                                          validator: _validateCredentials,
                                          autofillHints: const [
                                            AutofillHints.password
                                          ],
                                          onFieldSubmitted: (_) => _submit(),
                                          decoration: InputDecoration(
                                              labelText: '密码',
                                              suffixIcon: IconButton(
                                                  tooltip:
                                                      _hidden ? '显示密码' : '隐藏密码',
                                                  onPressed: () => setState(
                                                      () => _hidden = !_hidden),
                                                  icon: Icon(_hidden
                                                      ? Icons
                                                          .visibility_outlined
                                                      : Icons
                                                          .visibility_off_outlined)))),
                                      TextButton.icon(
                                          onPressed: () => setState(
                                              () => _advanced = !_advanced),
                                          icon: Icon(_advanced
                                              ? Icons.expand_less
                                              : Icons.expand_more),
                                          label: const Text('高级选项')),
                                      if (_advanced) ...[
                                        TextFormField(
                                            controller: _totp,
                                            decoration: const InputDecoration(
                                                labelText: '2FA 验证码'),
                                            keyboardType: TextInputType.number,
                                            inputFormatters: [
                                              FilteringTextInputFormatter
                                                  .digitsOnly,
                                              LengthLimitingTextInputFormatter(
                                                  6)
                                            ],
                                            validator: (value) =>
                                                value == null ||
                                                        value.isEmpty ||
                                                        value.length == 6
                                                    ? null
                                                    : '请输入 6 位验证码'),
                                        const SizedBox(height: 12),
                                        TextFormField(
                                            controller: _name,
                                            decoration: const InputDecoration(
                                                labelText: '节点名')),
                                        const SizedBox(height: 12),
                                      ],
                                      if (_error != null)
                                        Padding(
                                            padding: const EdgeInsets.only(
                                                bottom: 12),
                                            child: Text(_error!,
                                                style: TextStyle(
                                                    color:
                                                        colors.statusError))),
                                      FilledButton(
                                          onPressed: _busy ? null : _submit,
                                          child: _busy
                                              ? const SizedBox.square(
                                                  dimension: 20,
                                                  child:
                                                      CircularProgressIndicator(
                                                          strokeWidth: 2))
                                              : const Text('登录并同步 Docker 项目')),
                                    ]),
                              ))),
                      if (recent.isNotEmpty) const SectionTitle('最近连接的节点'),
                      for (final node in recent)
                        Card(
                            child: ListTile(
                          leading: const Icon(Icons.dns_outlined),
                          title: Text(node.label),
                          subtitle: Text(node.address),
                          trailing: const ListEndBadge.chevron(),
                          onTap: _busy ? null : () => _connect(node),
                        )),
                      const SizedBox(height: 14),
                      TextButton.icon(
                          onPressed:
                              _busy ? null : () => _connect(ServerNode.demo),
                          icon: const Icon(Icons.play_circle_outline),
                          label: const Text('进入 Mock 演示模式')),
                      if (_advanced)
                        TextButton(
                            onPressed: _busy
                                ? null
                                : () =>
                                    _connect(ServerNode.demo, password: '2fa'),
                            child: const Text('演示双重验证')),
                      const SizedBox(height: 16),
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.wifi_find),
                          title: const Text('局域网自动发现'),
                          subtitle: Text(_scanStatus ?? '查找当前 Wi-Fi 上的 Dockge'),
                          trailing: TextButton(
                            onPressed:
                                _scan == null && !_busy ? _scanLan : null,
                            child: const Text('扫描'),
                          ),
                        ),
                      ),
                      for (final node in _discovered.values)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.dns_outlined),
                            title: Text(node.label),
                            subtitle: Text(node.address),
                            trailing: _lanTarget == node.id
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : const ListEndBadge.chevron(),
                            onTap: _busy ? null : () => _openDiscovered(node),
                          ),
                        ),
                    ]),
              ))),
    );
  }
}

class TotpDialog extends StatefulWidget {
  const TotpDialog({super.key, this.isMock = false});
  final bool isMock;
  @override
  State<TotpDialog> createState() => _TotpDialogState();
}

class _TotpDialogState extends State<TotpDialog> {
  String _code = '';
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('双重身份验证'),
        content: TextField(
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
                labelText: '6 位验证码',
                helperText: widget.isMock ? '演示验证码 123456' : null),
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6)
            ],
            onChanged: (value) => setState(() => _code = value),
            onSubmitted: (value) {
              if (value.length == 6) Navigator.pop(context, value);
            }),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
              onPressed: _code.length == 6
                  ? () => Navigator.pop(context, _code)
                  : null,
              child: const Text('验证')),
        ],
      );
}
