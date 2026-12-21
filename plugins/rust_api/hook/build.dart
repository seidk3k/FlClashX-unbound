import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:flutter_rust_bridge_hooks/flutter_rust_bridge_hooks.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    if (input.userDefines['build_assets'] == false) {
      stdout.writeln('Skipping the Rust build: user-define build_assets=false');
      return;
    }
    await FlutterRustBridgeNativeAssetsBuilder(
      cratePath: 'rust',
      extraCargoEnvironmentVariables: _bindgenEnvironment(input),
    ).run(input: input, output: output);
  });
}

// rquickjs runs bindgen on Android, which must load the NDK's libclang; Linux
// NDKs before r26 keep it under lib64, later ones and every macOS NDK under lib.
Map<String, String> _bindgenEnvironment(BuildInput input) {
  if (!input.config.buildCodeAssets ||
      input.config.code.targetOS != OS.android) {
    return const {};
  }
  final compiler = input.config.code.cCompiler?.compiler;
  if (compiler == null) {
    return const {};
  }
  final llvmRoot = File.fromUri(compiler).parent.parent;
  for (final name in const ['lib', 'lib64']) {
    final directory = Directory(
      '${llvmRoot.path}${Platform.pathSeparator}$name',
    );
    if (directory.existsSync() && directory.listSync().any(_isLibclang)) {
      return {'LIBCLANG_PATH': directory.path};
    }
  }
  final envLibclang = Platform.environment['LIBCLANG_PATH'];
  if (envLibclang != null && envLibclang.isNotEmpty) {
    final envDir = Directory(envLibclang);
    final envFile = File(envLibclang);
    if (envFile.existsSync() ||
        (envDir.existsSync() && envDir.listSync().any(_isLibclang))) {
      final result = <String, String>{'LIBCLANG_PATH': envLibclang};
      final baseDir = envFile.existsSync()
          ? envFile.parent.parent
          : envDir.parent;
      final clangDir = Directory(
        '${baseDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}clang',
      );
      if (clangDir.existsSync()) {
        final resourceDirs = clangDir.listSync().whereType<Directory>().toList()
          ..sort((a, b) => b.path.compareTo(a.path));
        if (resourceDirs.isNotEmpty) {
          final resourceArg =
              '-resource-dir=${resourceDirs.first.path.replaceAll('\\', '/')}';
          final (targetTriple, sysrootTriple) =
              switch (input.config.code.targetArchitecture) {
                Architecture.arm64 => (
                  'aarch64-linux-android',
                  'aarch64-linux-android',
                ),
                Architecture.arm => (
                  'armv7-linux-androideabi',
                  'arm-linux-androideabi',
                ),
                Architecture.x64 => (
                  'x86_64-linux-android',
                  'x86_64-linux-android',
                ),
                Architecture.ia32 => (
                  'i686-linux-android',
                  'i686-linux-android',
                ),
                final arch => throw StateError('Unsupported Android arch: $arch'),
              };
          final sysroot =
              '${llvmRoot.path}${Platform.pathSeparator}sysroot'.replaceAll(
                '\\',
                '/',
              );
          final envKey =
              'BINDGEN_EXTRA_CLANG_ARGS_${targetTriple.replaceAll('-', '_')}';
          result[envKey] =
              '--sysroot=$sysroot -I$sysroot/usr/include/$sysrootTriple $resourceArg';
        }
      }
      return result;
    }
  }
  throw StateError(
    'No libclang under ${llvmRoot.path} (lib or lib64); the NDK Flutter '
    'passed cannot run bindgen for rquickjs',
  );
}

bool _isLibclang(FileSystemEntity entity) {
  return entity.path.split(Platform.pathSeparator).last.startsWith('libclang.');
}
