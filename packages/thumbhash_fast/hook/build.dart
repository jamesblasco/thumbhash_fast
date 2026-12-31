import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

Future<void> main(List<String> args) => build(args, (input, output) async {
  final library = CBuilder.library(
    name: input.packageName,
    assetName: 'src/render_native.dart',
    sources: ['src/render.c'],
  );
  await library.run(input: input, output: output);
});
