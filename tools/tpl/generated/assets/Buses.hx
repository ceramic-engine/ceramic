package assets;

import assets.AllAssets;

#if !macro
@:build(ceramic.macros.AudioBanksMacro.buildMixerNames('buses'))
#end
class Buses {}
