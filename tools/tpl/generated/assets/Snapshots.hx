package assets;

import assets.AllAssets;

#if !macro
@:build(ceramic.macros.AudioBanksMacro.buildMixerNames('snapshots'))
#end
class Snapshots {}
