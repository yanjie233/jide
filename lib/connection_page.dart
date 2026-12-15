import 'package:material_ui/material_ui.dart';

import 'cloud_controller.dart';
import 'domain.dart';
import 'design.dart';

class ConnectionPage extends StatefulWidget {
  final TaskStore store;
  final CloudController cloud;
  const ConnectionPage({super.key, required this.store, required this.cloud});
  @override
  State<ConnectionPage> createState() => _ConnectionPageState();
}

class _ConnectionPageState extends State<ConnectionPage> {
  late final server = TextEditingController(text: widget.cloud.server);
  final code = TextEditingController();
  late final name = TextEditingController(
    text: widget.cloud.deviceName ?? '我的手机',
  );
  late final base = TextEditingController(text: s.aiBaseUrl);
  late final model = TextEditingController(text: s.model);
  final keyInput = TextEditingController();
  late final timeout = TextEditingController(text: '${s.aiTimeoutSeconds}');
  final aiForm = GlobalKey<FormState>();
  final cloudForm = GlobalKey<FormState>();
  late String mode = s.aiMode;
  bool busy = false;
  Settings get s => widget.store.settings;
  CloudController get cloud => widget.cloud;
  @override
  void dispose() {
    for (final c in [server, code, name, base, model, keyInput, timeout]) {
      c.dispose();
    }
    super.dispose();
  }

  void toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String? url(String? value) {
    final u = Uri.tryParse((value ?? '').trim());
    return u == null ||
            u.scheme != 'https' ||
            u.host.isEmpty ||
            u.userInfo.isNotEmpty ||
            u.hasQuery ||
            u.hasFragment
        ? '请输入有效的 HTTPS 地址'
        : null;
  }

  Future<void> pair() async {
    if (!cloudForm.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      await cloud.pair(server.text, code.text, name.text);
      code.clear();
      toast(
        cloud.status == CloudStatus.synced
            ? '配对成功，已同步'
            : '配对成功，${cloud.error ?? '等待同步'}',
      );
    } catch (e) {
      toast(
        e is FormatException ? e.message.toString() : '无法连接服务器，请检查地址、网络和配对码',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> saveAI() async {
    if (!aiForm.currentState!.validate()) return;
    try {
      if (keyInput.text.isNotEmpty) await cloud.saveAIKey(keyInput.text.trim());
      s.aiMode = mode;
      s.aiBaseUrl = base.text.trim().replaceFirst(RegExp(r'/+$'), '');
      s.model = model.text.trim();
      s.aiTimeoutSeconds = int.parse(timeout.text);
      await widget.store.persist();
      keyInput.clear();
      if (mounted) setState(() {});
      toast('AI 配置已保存，失败或超时会自动回退本地解析');
    } catch (_) {
      toast('AI 密钥保存失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: cloud,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('云端同步与 AI')),
      body: PageFrame(
        child: ListView(
          key: const PageStorageKey('pair-and-ai'),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
          children: [
            Panel(
              divided: true,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: IconTile(
                    !cloud.paired
                        ? Icons.cloud_outlined
                        : cloud.status == CloudStatus.synced
                        ? Icons.cloud_done_outlined
                        : cloud.status == CloudStatus.syncing
                        ? Icons.cloud_sync_outlined
                        : Icons.cloud_off_outlined,
                  ),
                  title: Text(cloud.paired ? cloud.label : '云端未配对'),
                  subtitle: Text(
                    !cloud.paired
                        ? '任务保存在本机，可以离线记录。'
                        : cloud.error ??
                              (cloud.lastSync == null
                                  ? '等待同步'
                                  : '最近同步 ${dateText(DateTime.tryParse(cloud.lastSync!))}'),
                  ),
                  trailing: cloud.paired
                      ? TextButton(
                          onPressed: busy || cloud.status == CloudStatus.syncing
                              ? null
                              : () async {
                                  await cloud.sync();
                                  if (mounted) toast(cloud.error ?? '同步完成');
                                },
                          child: const Text('立即同步'),
                        )
                      : null,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('自动同步'),
                  subtitle: const Text('配对后自动上传更改，打开应用时检查更新'),
                  value: s.autoSync,
                  onChanged: (value) async {
                    s.autoSync = value;
                    await widget.store.persist();
                    if (value && cloud.paired) await cloud.sync();
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),
            SectionHeading(cloud.paired ? '设备配对' : '连接设备'),
            Panel(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
              divided: false,
              children: [
                Form(
                  key: cloudForm,
                  child: Column(
                    children: [
                      TextFormField(
                        key: const Key('cloudServer'),
                        controller: server,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(labelText: '服务器地址'),
                        validator: url,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                      ),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: name,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(labelText: '设备名称'),
                        maxLength: 80,
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? '请填写设备名称' : null,
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const Key('pairCode'),
                        controller: code,
                        obscureText: true,
                        enableSuggestions: false,
                        decoration: const InputDecoration(
                          labelText: '一次性配对码',
                          helperText: '从服务器管理页生成',
                        ),
                        autocorrect: false,
                        validator: (v) =>
                            v == null || v.trim().isEmpty ? '请填写配对码' : null,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: busy ? null : pair,
                              child: Text(
                                busy
                                    ? '连接中…'
                                    : cloud.paired
                                    ? '重新配对'
                                    : '连接并配对',
                              ),
                            ),
                          ),
                          if (cloud.paired)
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () async {
                                      await cloud.disconnect();
                                      if (mounted) setState(() {});
                                      toast('已断开，本地任务保留');
                                    },
                              style: TextButton.styleFrom(
                                foregroundColor: Theme.of(context)
                                    .colorScheme
                                    .error,
                              ),
                              child: const Text('断开'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),
            const HintLine(
              '更换服务器后需重新配对。删除任务也会同步到其他设备。',
              icon: Icons.info_outline_rounded,
            ),
            const SectionHeading('AI 录入'),
            Panel(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              divided: false,
              children: [
                const HintLine(
                  '快录先保存在本机，识别失败时保留本地结果。',
                  icon: Icons.auto_awesome_outlined,
                ),
                const SizedBox(height: 20),
                Form(
                  key: aiForm,
                  child: Column(
                    children: [
                      DropdownButtonFormField<String>(
                        key: const Key('aiMode'),
                        initialValue: mode,
                        isExpanded: true,
                        selectedItemBuilder: (context) => const [
                          Text('服务器 AI 配置', overflow: TextOverflow.ellipsis),
                          Text('App 内配置', overflow: TextOverflow.ellipsis),
                          Text('仅本地解析', overflow: TextOverflow.ellipsis),
                        ],
                        decoration: const InputDecoration(labelText: '解析方式'),
                        items: const [
                          DropdownMenuItem(
                            value: 'server',
                            child: Text('服务器 AI 配置'),
                          ),
                          DropdownMenuItem(
                            value: 'local',
                            child: Text('App 内配置 OpenAI 兼容接口'),
                          ),
                          DropdownMenuItem(value: 'off', child: Text('仅本地解析')),
                        ],
                        onChanged: (v) => setState(() => mode = v!),
                      ),
                      if (mode == 'server')
                        const Padding(
                          padding: EdgeInsets.only(top: 10, bottom: 6),
                          child: HintLine('使用管理页中的地址、模型和密钥。配对后，识别结果会自动更新到原任务。'),
                        ),
                      if (mode == 'local') ...[
                        const SizedBox(height: 18),
                        TextFormField(
                          key: const Key('aiBase'),
                          controller: base,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'OpenAI 兼容地址',
                            hintText: 'https://api.example.com/v1',
                          ),
                          validator: url,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                        ),
                        const SizedBox(height: 18),
                        TextFormField(
                          key: const Key('aiModel'),
                          controller: model,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(labelText: '模型名称'),
                          validator: (v) =>
                              v == null || v.trim().isEmpty ? '请填写模型名称' : null,
                          autocorrect: false,
                        ),
                        const SizedBox(height: 18),
                        TextFormField(
                          controller: keyInput,
                          textInputAction: TextInputAction.next,
                          obscureText: true,
                          enableSuggestions: false,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: 'API Key',
                            helperText: cloud.hasAIKey
                                ? '已保存；留空保留原密钥'
                                : '密钥保存在本机安全存储，不会同步',
                          ),
                        ),
                        if (cloud.hasAIKey)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () async {
                                await cloud.saveAIKey('');
                                if (mounted) setState(() {});
                                toast('本机 AI 密钥已清除');
                              },
                              child: const Text('清除已有密钥'),
                            ),
                          ),
                      ],
                      const SizedBox(height: 18),
                      TextFormField(
                        key: const Key('aiTimeout'),
                        controller: timeout,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: mode == 'server'
                              ? '云端 AI 处理时间 / 秒'
                              : 'AI 超时 / 秒',
                          helperText: mode == 'server'
                              ? '后台至少等待 60 秒，不阻塞输入；上限仍受服务器配置约束'
                              : '1–120 秒，失败时保留本地任务',
                        ),
                        validator: (v) {
                          final n = int.tryParse(v ?? '');
                          return n == null || n < 1 || n > 120
                              ? '请输入 1–120 秒'
                              : null;
                        },
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: saveAI,
                          child: const Text('保存 AI 配置'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
