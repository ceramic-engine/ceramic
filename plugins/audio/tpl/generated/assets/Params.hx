package assets;

import assets.AllAssets;

#if !macro
@:build(ceramic.macros.AudioBanksMacro.buildMixerNames('params'))
#end
class Params {}
