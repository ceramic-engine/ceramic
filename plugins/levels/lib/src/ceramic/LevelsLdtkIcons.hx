package ceramic;

/**
 * What stands for each icon of the atlas that comes with LDtk
 * (`LdtkIcons`, tiles of 16 pixels) in a levels file, which does not have
 * that atlas: the name of a Lucide icon (as of Lucide 1.89.0) and a color read from the pixels
 * of the tile. A tile that is a pattern to fill a zone with has no icon,
 * only a background (`veil` or `fill`).
 *
 * The table was written by looking at the atlas tile by tile. One row of
 * the atlas per line: `row|column:name:color ...`, with a fourth part
 * when the drawing has to be turned to face the way the tile does: `r`
 * and degrees clockwise (a multiple of 45), `x` mirrored on x, `y` on y
 * (`r45`, `x`, `r90x`).
 */
class LevelsLdtkIcons {

    /** The size of a tile of the atlas, in pixels. */
    public static inline final TILE:Int = 16;

    static var table:Map<Int, LevelsLdtkIcon> = null;

    /**
     * The icon of the tile at these pixels of the atlas, or null when the
     * atlas has nothing there. `name` is null for a tile that only gives
     * a background.
     */
    public static function at(x:Int, y:Int):Null<LevelsLdtkIcon> {

        if (table == null) {
            table = new Map();
            for (line in ROWS) {
                final bar = line.indexOf('|');
                final row = Std.parseInt(line.substr(0, bar));
                for (entry in line.substr(bar + 1).split(' ')) {
                    final parts = entry.split(':');
                    final veil = parts[1].charAt(0) == '~';
                    // What turns the drawing to face the way the tile does: `r` and degrees, `x`, `y`
                    var rotate = 0;
                    var flipX = false;
                    var flipY = false;
                    if (parts.length > 3) {
                        var turn = parts[3];
                        if (turn.indexOf('x') != -1) flipX = true;
                        if (turn.indexOf('y') != -1) flipY = true;
                        turn = StringTools.replace(StringTools.replace(turn, 'x', ''), 'y', '');
                        if (turn.charAt(0) == 'r') rotate = Std.parseInt(turn.substr(1));
                    }
                    table.set(Std.parseInt(parts[0]) + row * 64, {
                        name: veil ? null : parts[1],
                        background: veil ? parts[1].substr(1) : null,
                        color: '#' + parts[2].toUpperCase(),
                        rotate: rotate,
                        flipX: flipX,
                        flipY: flipY
                    });
                }
            }
        }
        return table.get(Std.int(x / TILE) + Std.int(y / TILE) * 64);

    }

    static final ROWS:Array<String> = [
        '0|1:heart:b80c35 2:heart:6065b8 3:star:1c82e4 4:star:5a5eb8 5:timer:b9ccc6 6:skull:91afb8 7:sword:0a71ce:x 8:shield:b86b56 9:shopping-bag:c28e54 10:circle-dollar-sign:e1a33b 11:coins:d3943c 12:circle-dollar-sign:b9ccc7 13:coins:b8cbc6 14:wifi:2980b8 15:rss:267eb8 16:~veil:1be577 17:~veil:e4231c 18:~veil:45d0f1 19:~veil:208ffa 20:~veil:c672f0 21:~veil:ffff79 22:~veil:aec3be 23:~veil:989fb8 24:~veil:fffff6 25:lightbulb:e0c528 26:lightbulb-off:aab8b1 27:cog:afc2be 28:cog:afc2bd',
        '1|0:pointer:c6d2c8:r90 1:pointer:c6d2c8:r270 2:book-open:a081b8 3:notebook-pen:8e84b8 4:book-open-text:ac83b8 5:map:c39054 6:map:b89d75 7:file-question-mark:c69756 8:box:b84f6a 9:package-search:b84e69 10:message-square-more:dde4e0 11:message-square-exclamation-point:dde4e0 12:message-circle-question-mark:d6dedb 13:message-square-heart:e05563 14:face-slightly-smiling:e0e6e2 15:face-slightly-frowning:e0e6e2 16:square-dashed:1be577 17:square-dashed:e4231c 18:square-dashed:45d0f1 19:square-dashed:208ffa 20:square-dashed:c672f0 21:square-dashed:ffff79 22:square-dashed:aec3be 23:square-dashed:989fb8 24:square-dashed:fffff6 25:circle-dot:c21916 26:circle-dot:d0211e 27:square:e0221b 28:archive:b8633c',
        '2|0:house:b84d10 1:table:d39778 2:notebook-pen:99a7b8 3:save:0976d6 4:hard-drive-download:1e87b8 5:hard-drive-upload:1676c9 6:lock:dc7726 7:search:afb8af 8:settings:7aa2b8 9:settings:83aabb 10:arrow-up-down:b81034 11:arrow-left-right:b81034 12:volume:f8e31f 13:volume:f8e31f 14:volume-1:f6dd20 15:volume-2:efd323 16:~fill:1ae277 17:~fill:c41918 18:~fill:31aade 19:~fill:046cd2 20:~fill:9e57d4 21:~fill:f3cb5d 22:~fill:acc1bc 23:~fill:8472b8 24:~fill:fdfdf4 25:text-align-justify:a5b8b2 26:text-align-justify:b86743',
        '3|0:house:c2d9d8 1:table:c4d7d6 2:notebook-pen:cededc 3:save:adbbbe 4:hard-drive-download:b5c4c6 5:hard-drive-upload:bbc9ca 6:lock:c7d5d4 7:search:bdcdce 8:settings:cee1df 9:settings:cfe0dd 10:arrow-up-down:ecf5ef 11:arrow-left-right:ecf5ef 12:volume:ddeeea 13:volume:ddeeea 14:volume-1:daede9 15:volume-2:d7ebe7 16:square:1adf77 17:square:b80d18 18:square:1576c4 19:square:0469ce 20:square:6e34b8 21:square:e28336 22:square:a8bdba 23:square:5a5eb8 24:square:f8faf1',
        '4|0:chevron-up:d4eae7 1:chevron-down:f6faf3 2:chevron-right:e5f2ed 3:chevron-left:e5f2ed 4:eye:e8f3ed 5:bed:e5f2ed 6:ellipsis:fffff6 7:circle-question-mark:bbcfd0 8:circle-exclamation-point:c5d3d3 9:check:cde0de 10:x:dbede9 11:heart:cbd8cd 12:star:bcd1cb 13:timer:bfcfc7 14:thumbs-up:bacec9 15:flag:c0d2cb 16:square-dashed:19dd78 17:square-dashed:b80c18 18:square-dashed:1272c3 19:square-dashed:0467cc 20:square-dashed:6c31b8 21:square-dashed:e27e32 22:square-dashed:a6bbb8 23:square-dashed:9b7ab8 24:square-dashed:f5f7ef',
        '5|0:pointer:dce7d9 1:pointer:dde8d9:r90 2:pointer:dde8d9:r270 3:pointer:dde8d9:r180 4:pointer:ccdcd3:r45 5:pointer:e1eada:r45 6:pointer:ccdcd3:r315 7:pointer:e0eada:r315 8:hand:e5eedd 9:hand-grab:dbe6d8 10:hand:e8eedd 11:hand-grab:e4ecdb 12:hand-grab:cbdcd3 13:pointer:cdded4:r45 14:pointer:cdded4:r315 15:hand-grab:cbdcd3 16:arrow-big-up:d6ebe7 17:arrow-big-down:d6ebe7 18:arrow-big-left:d6ebe7 19:arrow-big-right:d6ebe7 20:arrow-big-up:b81217 21:arrow-big-down:b81217 22:arrow-big-left:b81217 23:arrow-big-right:b81217 24:arrow-big-up:15bb7d 25:arrow-big-down:15bb7d 26:arrow-big-left:15bb7d 27:arrow-big-right:15bb7d',
        '6|0:chevrons-up:e98300 1:chevrons-down:c44802 2:chevrons-up:ef8d00 3:chevrons-down:f79900 4:chevrons-up:15a7eb 5:chevrons-down:14acf2 6:chevrons-up:5ab829 7:chevrons-down:5db825 8:chevrons-up:aa5fc9 9:chevrons-down:8d44b8 10:chevrons-up:a1b8b8 11:chevrons-down:9eb4b8 12:chevrons-up:c3d7cf 13:chevrons-down:91aeb8 14:chevrons-up:edc329 15:chevrons-down:edc329 16:arrow-big-up:ea872b 17:arrow-big-down:ea872b 18:arrow-big-left:ea872b 19:arrow-big-right:ea872b 20:arrow-big-up:0c6ceb 21:arrow-big-down:0c6ceb 22:arrow-big-left:0c6ceb 23:arrow-big-right:0c6ceb 24:chevrons-up:d6ebe7 25:chevrons-down:d6ebe7 26:chevrons-left:d6ebe7 27:chevrons-right:d6ebe7',
        '7|0:sun:b86746 1:moon:b5e0ed 2:moon:b5e0ed 3:sunrise:b85e52 4:sunset:b86051 5:sun-medium:b87c52 6:cloud:b5e0ed 7:cloud-sun:b89770 8:cloud-moon:b5e0ed 9:cloud-rain:499cdc 10:cloud-snow:82d1f1 11:cloudy:8ca7b8 12:cloud-drizzle:3c91d6 13:cloud-lightning:b8967e 14:rainbow:b8b553 15:rainbow:ce7e3b 16:key:19db78:r45 17:key:b80e18:r45 18:key:235cbc:r45 19:key:1375d4:r45 20:key:6f32b8:r45 21:key:e48434:r45 22:key:8da0b8:r45 23:key:9b7fb8:r45 24:key:d7dee3:r45',
        '8|0:sparkles:ffd40e 1:sparkles:dfa113 2:sparkle:ddac1c 3:sparkles:f2c010 4:fan:6357b8 5:fan:6357b8 6:orbit:b85cb4 7:square-dashed:6557b8 8:sparkle:ffcf0c 9:bomb:ca5503 10:rectangle-vertical:2a98d7 11:fan:0d93f9 12:arrow-up-right:3db2eb 13:arrow-down-right:3db2eb 14:arrow-up:2094e3 15:arrow-down:2094e3 16:lock:18d07a 17:lock:bf1718 18:lock:2081d8 19:lock:116fc9 20:lock:8d40ce 21:lock:f1ab41 22:lock:8da0b8 23:lock:9f81b8 24:lock:c7cfd5',
        '9|0:flame:d1470c 1:flame:d43c14 2:flame:d04118 3:flame-kindling:d23c11 4:droplet:2070db 5:droplets:274aca 6:waves-horizontal:1b7dd9 7:waves-horizontal:1a8add 8:snowflake:2845c0 9:snowflake:274ac7 10:snowflake:2f34b8 11:snowflake:179ee9 12:zap:f4d214 13:cloud-lightning:ce9022 14:zap:ebb310 15:zap:c7951f 16:flag:17cb7b 17:flag:c51918 18:flag:1987e2 19:flag:1065b8 20:flag:8733b8 21:flag:e08629 22:flag:b8796f 23:flag:b8754e 24:flag:b89d9e',
        '10|0:tornado:46b842 1:wind:3fb845 2:wind:3cb846 3:leaf:5ec625 4:leaf:b89922 5:sprout:5dc426 6:tree-deciduous:74b81e 7:tree-pine:50b83b 8:mountain:b85307 9:mountain-snow:b86353 10:mountain:b84d0a 11:hexagon:b0b8b5 12:hexagon:aeb6b8 13:wind:b0b8b6 14:flame:c05803 15:gem:94b88f 16:check:18d479 17:check:b81417 18:check:2176cf 19:check:116ac1 20:check:823bc4 21:check:eda03d 22:check:8da0b8 23:check:9177b8 24:check:c2cad0',
        '11|0:slice:abb88a 1:slice:49b846 2:slice:dc7d06 3:slice:4961db 4:slice:6456b8 5:slice:b85f67 6:slice:2f82c4 7:slice:2f82c4 8:slice:2aabf6 9:slice:1da1f7 10:sparkle:aad187 11:sparkle:b0d27f 12:chevrons-right:8231b8 13:arrow-up-right:8938b8 14:move-horizontal:9541bd 15:shuffle:7728b8 16:star:19d779 17:star:b80e18 18:star:1e57bd 19:star:116cc5 20:star:6c2eb8 21:star:d17126 22:star:8da0b8 23:star:8c74b8 24:star:b1bbc2',
        '12|0:skull:b5cac8 1:flame:ffb612 2:droplet:2d92d2 3:sparkles:ba70cf 4:skull:b5cac8 5:flame:ffb612 6:droplet:2d92d2 7:sparkles:ba70cf 8:flame:f9a517 9:shield:63b85a 10:shield:53b84e 11:shield-exclamation-point:3fb855 12:shield-exclamation-point:95b6b8 13:shield-x:c8a219 14:shield-exclamation-point:ffb404 15:snowflake:2170ce 16:x:18d279 17:x:b80e18 18:x:1f58bc 19:x:116dc6 20:x:6d2fb8 21:x:c87127 22:x:8da0b8 23:x:8d79b8 24:x:b2bbc2',
        '13|0:droplets:2552c6 1:droplets:734bc4 2:droplets:52b82e 3:circle-dot:4299c4 4:disc:c0d1ca 5:zap:e7ad11 6:flame:d43c14 7:box:1c6ad0 8:wind:1d7de2 9:heart-crack:e73228 10:bed:edfbf9 11:shrink:da4c45 12:audio-lines:2167d8 13:audio-lines:b8467c 14:rotate-cw:48b847 15:x:ff2b3c 16:circle:17cb7a 17:circle:b81418 18:circle:1666ce 19:circle:1065b8 20:circle:7930c1 21:circle:b83c0b 22:circle:8da0b8 23:circle:766db8 24:circle:b7c0c7',
        '14|0:snail:7a5bb8 1:rotate-cw:e57c01 2:hand:7728b8 3:droplets:b82f58 4:feather:4a95b8 5:square-check:3fb83c 6:skull:6d43c1 7:hourglass:e1bd29 8:hourglass:e3c022 9:hourglass:d1a61a 10:clock:b84f1d 11:clock-arrow-up:b86844 12:clock-arrow-down:b86e4d 13:star:ffde11 14:sparkles:ffde11 15:sparkles:ffdd11 16:grid-3x3:1be577 17:grid-3x3:e4231c 18:grid-3x3:45d0f1 19:grid-3x3:208ffa 20:grid-3x3:c672f0 21:grid-3x3:ffff79 22:grid-3x3:aec3be 23:grid-3x3:989fb8 24:grid-3x3:fffff6',
        '15|0:person-arms-spread:c7d8d0 1:person-arms-spread:92e0f0 2:person-arms-spread:e498e8 3:person-arms-spread:ffd642 4:person-arms-spread:ebc6aa 5:person-arms-spread:e88200 6:person-arms-spread:38a7b8 7:person-arms-spread:b85e6d 8:person-arms-spread:91d958 9:person-arms-spread:ffa600 10:person-arms-spread:edc329 11:person-arms-spread:fff719 12:person-arms-spread:b84376 13:ghost:62cefc 14:sprout:673dbe 15:fish:a4b9b6 16:hash:1be577 17:hash:e4231c 18:hash:45d0f1 19:hash:208ffa 20:hash:c672f0 21:hash:ffff79 22:hash:aec3be 23:hash:989fb8 24:hash:fffff6',
        '16|0:shopping-bag:b84571 1:shopping-bag:b84b6b 2:shopping-bag:b8886c 3:shopping-bag:cc5f19 4:box:b84c6b 5:package:b85067 6:gift:0f80e2 7:gift:d2212f 8:gift:3cb834 9:flask-conical:b87288 10:flask-conical:b8806b 11:flask-conical:909ab8 12:archive:b87f4f 13:boxes:b87c66 14:cooking-pot:8ea9b8 15:cooking-pot:4bb846 16:~veil:1be577 17:~veil:e4231c 18:~veil:45d0f1 19:~veil:208ffa 20:~veil:c672f0 21:~veil:ffff79 22:~veil:aec3be 23:~veil:989fb8 24:~veil:fffff6',
        '17|0:flask-round:b85069 1:flask-round:d4261e 2:flask-round:1a82c5 3:flask-round:b85f21 4:flask-round:b87163 5:flask-round:b8211a 6:flask-round:b8af50 7:flask-round:b85428 8:flask-round:3272b8 9:flask-round:456db8 10:flask-round:6061b8 11:flask-round:a3b7b8 12:flask-round:b8713e 13:flask-round:a4afb8 14:flask-round:b85365 15:flask-round:ca761e 16:scan:1be577 17:scan:e4231c 18:scan:45d0f1 19:scan:208ffa 20:scan:c672f0 21:scan:ffff79 22:scan:aec3be 23:scan:989fb8 24:scan:fffff6',
        '18|0:leaf:62cb24 1:leaf:67d121 2:leaf:ffcb42 3:leaf:c27d2a 4:leafy-green:50b82c 5:leafy-green:b80a18 6:leafy-green:17b881 7:leafy-green:17cd60 8:leafy-green:52be27 9:leafy-green:17b85e 10:leafy-green:17cc60 11:flower-2:b8091c 12:flower-2:b8081c 13:flower:b85a4e 14:clover:61c924 15:clover:61c924',
        '19|0:apple:d6381c 1:citrus:eaac04 2:apple:14b84c 3:carrot:81b0b8 4:cherry:bc4523 5:apple:f68b07 6:carrot:b87516 7:nut:b87c4e 8:grape:b8301c 9:leafy-green:23b848 10:leafy-green:65b849 11:citrus:3cb842 12:vegan:8f5db8 13:grape:31b83f 14:wheat:e0a84b 15:wheat:98b825',
        '20|0:pizza:fbba29 1:croissant:b86461 2:drumstick:b85663 3:beef:b80412 4:egg:b85a5f 5:egg-fried:b86b54 6:banana:cf8e00 7:banana:e3be08 8:sandwich:e37707 9:popcorn:b8380e 10:cookie:b8545c 11:cake:b83333 12:cake-slice:b85707 13:cake-slice:b84008 14:cake-slice:b85145 15:milk:b86a34',
        '21|0:sprout:b85165 1:sprout:b83b52 2:sprout:1b82d4 3:sprout:1cb858 4:sprout:6c2ab8 5:salad:5db843 6:wine:b8383c 7:wine:33b861 8:wine:a0b4b8 9:wine:b83e42 10:beer:b84d6b 11:beer:b85e57 12:cookie:b84010 13:candy:bf7118 14:candy:c31815 15:candy:13a2eb',
        '22|0:key:b84c6a 1:key:afb8b7 2:key:b86e30 3:key:647bb8 4:key:b85c56 5:key:b86834 6:key-round:b8404a 7:hand-coins:b86152 8:hand-coins:b85363 9:coins:c28139 10:coins:c38139 11:coins:d5e1d2 12:coins:d0dccf 13:coins:bd9558 14:coins:bf7e39 15:coins:bd7c39',
        '23|0:book:b83e50 1:book:4e8bb8 2:book:b89b7a 3:book:72b848 4:book-open:5db8ab 5:book-open:18b851 6:book:4a89b8 7:book-open:2961b8 8:book-open:1993e0 9:book:cb302f 10:book-open:b86b90 11:book-open:d6493c 12:book:b83989 13:book:b83b85 14:book:b88e7b 15:book:b88e49',
        '24|0:mail:b8795e 1:tablet:b88a73 2:scroll:c28f4b 3:scroll:bc8550 4:scroll:bb896b 5:scroll:c76750 6:file-text:b86261 7:file-up:b88e53 8:file-down:b83d4e 9:image:d26e4e 10:lamp:8ca6b8 11:lamp:b8974e 12:flame:fb9432 13:lasso:f1c262 14:milestone:a0b6b8 15:milestone:9fb5b8',
        '25|0:eighth-notes:dd8a09 1:megaphone:c67710 2:drum:b86422 3:guitar:b84571 4:guitar:b8496d 5:drum:4e65b8 6:wand:8884b8 7:wand:a2b8b6 8:triangle:8e9ab8 9:venetian-mask:b1b8b1 10:megaphone:b86841 11:book:3174b8 12:eighth-notes:98afb8 13:eighth-note:98afb8 14:half-note:98afb8 15:sixteenth-notes:98afb8',
        '26|0:crown:e6aa28 1:lamp:e2a423 2:trophy:b87328 3:trophy:b89267 4:watch:b8a381 5:cooking-pot:b8916d 6:search:c78427 7:frame:6c9eba 8:frame:b87e35 9:brush:d5972e 10:square:b86a60 11:paw-print:b85362 12:cylinder:b86a47 13:flame:b86536 14:cylinder:b85464 15:flame:b86146',
        '27|0:sword:1b7ac8:x 1:sword:1f80ca:x 2:sword:3484be:x 3:sword:0d63b8:x 4:sword:6993b8:x 5:sword:1a83d4:x 6:sword:1f94e4:x 7:sword:0877d8:x 8:sword:629eb8:x 9:sword:2285ce:x 10:sword:34a0de:x 11:sword:ee952f:x 12:sword:abb5b8:x 13:sword:bd490b:x 14:sword:117bc8:x 15:sword:823bd0:x',
        '28|0:sword:3271b8:x 1:sword:a8b8b8:x 2:sword:5a90b8:x 3:sword:228cd7:x 4:axe:5689b8 5:axe:cc2825 6:axe:4d89b8 7:axe:399ad3 8:axe:c2440d 9:axe:197bcb 10:axe:a24cdd 11:pickaxe:5b89b8 12:pickaxe:3586bd 13:pickaxe:b83b0d 14:pickaxe:0d69bf 15:pickaxe:9048d0',
        '29|0:sword:688fb8:x 1:sword:3c7fba:x 2:sword:899bb8:x 3:sword:b86a57:x 4:sword:0d71cb:x 5:sword:3781bb:x 6:sword:1378cd:x 7:sword:98b8b2:x 8:sword:a7a9b8:x 9:sword:b84a09:x 10:sword:0d64ba:x 11:sword:824fb8:x 12:sword:b87980:x 13:sword:f57920:x 14:sword:1167d0:x 15:sword:7135c6:x',
        '30|0:hammer:b87a59 1:hammer:bb7d56 2:hammer:bb765c 3:wand:b83d4a 4:wand:bb765c 5:wand:7eb841 6:wand:46b824 7:wand:e9782d 8:wand:3879b8 9:pickaxe:b87d61 10:wand:7850b8 11:wand:f2a742 12:wand:8781b8 13:wand:b83c0d 14:wand:1180cc 15:wand:983ae1',
        '31|0:wand:b84376 1:wand:91b858 2:wand:cb7536 3:wand:db8f3a 4:wand:8ba7b8 5:wand:b858a1 6:wand:b87b67 7:wand:8557b8 8:hammer:b86d5a 9:hammer:b86d59 10:hammer:b87b42 11:hammer:b85c67 12:hammer:b87a76 13:wand:b8460a 14:wand:1183cf 15:wand:7435c9',
        '32|0:sword:6498b8:x 1:sword:328dd0:x 2:sword:1f8cda:x 3:sword:f15b19:x 4:sword:177dd7:x 5:sword:8a3ed4:x 6:hammer:8ca6b8 7:hammer:b4a9b8 8:hammer:b8754d 9:magnet:4266b8 10:lasso:c78767 11:lasso:6c82b8 12:lasso:39b85a 13:lasso:b8400c 14:lasso:1d71b8 15:lasso:7235c8',
        '33|0:target:b86e5a 1:target:b86d51 2:target:b88d7b 3:target:b87357 4:target:89adb8 5:target:f3ac48 6:target:dd9147 7:crosshair:b87259 8:crosshair:b86c4b 9:crosshair:85a6b8 10:move-up-right:b8151c 11:move-up-right:b87a48 12:move-up-right:b85d35 13:move-up-right:b8360e 14:move-up-right:0b55cd 15:move-up-right:863fd1',
        '34|0:target:b87358 1:target:d18f51 2:target:b86747 3:undo-2:b83333 4:undo-2:b87b5c 5:asterisk:8ca7b8 6:sword:b89fa4:x 7:package:b84947 8:package:b86f4c 9:package:b86b44 10:bomb:b84152 11:bomb:b83f33 12:bomb:b80719 13:bomb:b8041a 14:bomb:b80f1d 15:bomb:b8091b',
        '35|0:crosshair:8ca7b8 1:crosshair:b88077 2:crosshair:b8415d 3:crosshair:b86555 4:crosshair:b87e73 5:crosshair:5f76b8 6:crosshair:6e77b8 7:box:b8523c 8:package-open:b8582d 9:package:c07e21 10:package-open:b85632 11:package:b83037 12:package:7bb83a 13:package:d02e39 14:package:5c35b8 15:package:b649b8',
        '36|0:shield:b84f65 1:shield:b85262 2:shield:b8545e 3:shield:f38453 4:shield:f18052 5:shield:df7b53 6:shield:b89179 7:shield:3fb849 8:shield:ca4526 9:shield:b89d68 10:shield:90a7b8 11:shield:97b1b8 12:shield:b8b5b6 13:shield:a1b8b5 14:shield:a0b8b5 15:shield:a1b8b5',
        '37|0:shield:b8545e 1:shield:b85263 2:shield:b85164 3:shield:b8654d 4:shield:b86849 5:shield:b86a46 6:shield:cd8e50 7:shield:d09554 8:shield-plus:c46c7a 9:shield:ce8841 10:shield:375bce 11:shield:ef5a3e 12:shield:9756ca 13:shield:324fc1 14:shield:f18939 15:shield:914ad1',
        '38|0:shirt:b85765 1:shirt:a2b8b8 2:shirt:b87c67 3:shirt:b86363 4:shirt:b87660 5:shirt:b4c4c1 6:shirt:b85068 7:shirt:b85265 8:shirt:b8987e 9:shirt:0974d3 10:shirt:17b852 11:shirt:0885e6 12:shirt:dc4341 13:shirt:714dc8 14:shirt:b86360 15:shirt:b86d42',
        '39|0:shirt:b89eaa 1:shirt:b8723c 2:shirt:b85264 3:shirt:b890a1 4:shirt:b86e41 5:shirt:b85960 6:shirt:b8645f 7:shirt:b86b43 8:shirt:b8818b 9:shirt:99a7b8 10:shirt:b8767c 11:shirt:b83f0d 12:shirt:1d64c3 13:shirt:8037d1 14:shirt:b85737 15:shirt:9f79b8',
        '40|0:shirt:b85266 1:shirt:b86661 2:shirt:b8664a 3:shirt:9eb3b8 4:shirt:a4b6b8 5:shirt:b86a45 6:shirt:b8644c 7:shirt:b87a69 8:shirt:b86945 9:shirt:30b84c 10:shirt:6b9cb8 11:shirt:c1521a 12:shirt:7e3ecb 13:shirt:b8713d 14:shirt:9186b8 15:shirt:b80e19',
        '41|0:shirt:b85a68 1:shirt:a2b5b8 2:shirt:b80418 3:shirt:0ca0f9 4:shirt:4eb835 5:shirt:7f37d0 6:shirt:b8b6a1 7:shirt:b81117 8:shirt:8ca7b8 9:shirt:abb8b8 10:shirt:bfcbc9 11:shirt:bdc9c8 12:shirt:bfcac9 13:shirt:8246c8 14:shirt:a7b5b8 15:shirt:b80818',
        '42|0:shirt:b85461 1:shirt:b85462 2:shirt:0b9df9 3:shirt:9db1b8 4:shirt:b84374 5:shirt:b8476f 6:shirt:0a92ef 7:shirt:8babb8 8:shirt:4f8dbb 9:shirt:6d9ab8 10:shirt:d2dbd6 11:shirt:773bb8 12:shirt:c7d1cf 13:shirt:b9b5b4 14:shirt:b892a8 15:shirt:b8666f',
        '43|0:shirt:b8595f 1:shirt:b85163 2:shirt:b84b69 3:shirt:b89d8e 4:shirt:9bb1b8 5:shirt:b8b3ae 6:shirt:27b853 7:shirt:0886e8 8:shirt:c21818 9:shirt:9642dd 10:shirt:8fa8b8 11:shirt:b8946f 12:shirt:b8624f 13:shirt:0986e6 14:shirt:b84472 15:shirt:a0b2b8',
        '44|0:hard-hat:b85066 1:hard-hat:b85165 2:hard-hat:a1b4b8 3:hard-hat:a1b4b8 4:hard-hat:a1b5b8 5:hard-hat:4781b8 6:hard-hat:b85f67 7:hard-hat:a6b7b8 8:hard-hat:b8733b 9:hard-hat:a1b4b8 10:hard-hat:b86b51 11:hard-hat:b8654a 12:hard-hat:b88888 13:hard-hat:a4b5b8 14:hard-hat:b86f57 15:hard-hat:b81218',
        '45|0:hard-hat:b84672 1:hard-hat:b8a29e 2:hard-hat:b84f68 3:hard-hat:b8001b 4:hard-hat:b8041a 5:hard-hat:1b86d5 6:hard-hat:1a8fdd 7:hard-hat:657bb8 8:hard-hat:b8374f 9:hard-hat:b82529 10:hard-hat:8ca7b8 11:hard-hat:0c98f1 12:crown:b1bcb9 13:crown:b89157 14:crown:b83f40 15:venetian-mask:b6a6b8',
        '46|0:hand:b84c6a 1:hand:b5c2c3 2:hand:bac6c6:r45 3:hand:a1b5b8:r45 4:hand:b84e68 5:hand:b86560:r45 6:hand:b89b9b 7:hand:b86846:r45 8:hand:b8733b 9:hand:b86e41:r45 10:hand:60b836:r45 11:hand:b8480a:r45 12:hand:1967cb:r45 13:hand:8547bc:r45 14:hand:b88888 15:hand:b86e73',
        '47|0:footprints:b84a6a 1:footprints:b84a6c 2:footprints:b85361 3:footprints:b84d69 4:footprints:a2b5b8 5:footprints:aeb8aa 6:footprints:b87b6e 7:footprints:b88080 8:footprints:15b849 9:footprints:3164b8 10:footprints:b80f18 11:footprints:b85066 12:footprints:9cb1b8 13:footprints:b88a5b 14:hand-grab:375acd 15:hand-grab:b81317',
        '48|0:footprints:b84275 1:footprints:b84c6a 2:footprints:66b839 3:footprints:125cc6 4:footprints:b83f0c 5:footprints:742dbf 6:footprints:b85d60 7:footprints:b86051 8:footprints:b8828a 9:footprints:b8634e 10:footprints:a3b5b8 11:footprints:b86c43 12:footprints:aab8b6 13:footprints:b86947 14:footprints:b8a7ab 15:footprints:b8654c',
        '49|0:rectangle-horizontal:b84275 1:rectangle-horizontal:b8565d 2:rectangle-horizontal:a0b5b8 3:rectangle-horizontal:9eb3b8 4:rectangle-horizontal:b87454 5:rectangle-horizontal:b8496d 6:rectangle-horizontal:e0a01f 7:circle-dashed:b8a13a 8:circle-dashed:b89590 9:circle-dashed:be5828 10:circle-dashed:cbd3ca 11:circle-dashed:a8b8b7 12:gem:6293c2 13:gem:b85039 14:gem:9a80b8 15:gem:b86b5d',
        '50|0:circle-dot:3c4cb8 1:circle-dot:afb81c 2:circle-dot:8272b8 3:circle-dot:b87029 4:gem:4452b8 5:gem:c5901f 6:circle-dot:3141b8 7:circle-dot:d3942f 8:glasses:2b41b8 9:glasses:8ca7b8 10:glasses:98afb8 11:glasses:9aaeb8 12:venetian-mask:b8743b 13:venetian-mask:b87539 14:venetian-mask:b98790 15:venetian-mask:b81c1c',
        '51|0:ribbon:bbc6bf 1:ribbon:0da3f9 2:ribbon:b8001b 3:feather:c4cfc0 4:gem:b8392b 5:circle-dashed:b8424c 6:circle-dashed:9998b8 7:medal:b82413 8:medal:3f8fb8 9:medal:b82711 10:medal:4792b8 11:trophy:b84d6c 12:trophy:8facb8 13:trophy:e4a624 14:trophy:cc731a 15:trophy:b8985b',
        '52|0:bookmark:d91b24 1:flag:e1542c 2:bookmark:0385f5 3:flag:669cb8 4:bookmark:27b87d 5:flag:56b890 6:bookmark:dac69f 7:flag:ba9264 8:bookmark:12aff9 9:flag:1391da 10:bookmark:bb4625 11:flag:b84236 12:bookmark:f5e267 13:flag:b87040 14:bookmark:b85564 15:flag:b84d6a',
        '53|0:hexagon:a5b8b7 1:hexagon:a4b8b8 2:hexagon:a5b8b8 3:hexagon:a4b8b8 4:hexagon:b85f68 5:hexagon:b84e6a 6:hexagon:b85267 7:hexagon:b84f67 8:brick-wall:b84a6c 9:hexagon:99b0b8 10:hexagon:b84a6c 11:hexagon:9fb6b8 12:soup:b84275 13:soup:b8476f 14:soup:a6b8b8 15:soup:a8b8b7',
        '54|0:fish:577eb8 1:fish:6a9eb8 2:fish:d7a022 3:fish:939db8 4:fish:c8935b 5:fish:c5c7bb 6:fish:eeaf1f 7:shell:c78f62 8:shell:abb8b3 9:shell:a9b8b3 10:anchor:8b8bb8 11:feather:3e8ed4 12:feather:b88361 13:feather:afb9b0 14:feather:3d93e7 15:feather:ef610c',
        '55|0:feather:90a0b8 1:feather:8ca7b8 2:worm:16c17c 3:worm:9bb5b8 4:worm:b84d69 5:bone:b84670 6:bone:a8b8b2 7:bone:b8818d 8:bone:b85c5c 9:bone:48b864 10:triangle:cb8d28 11:bone:aebab4 12:bone:bcc8c0 13:bone:b0bdb7 14:skull:afbab5 15:eye:b85b79',
        '56|0:bug:7363b8 1:bug:15b884 2:bug:b84275 3:bug:b84275 4:bug:2b53b8 5:worm:b85b84 6:turtle:b84c6a 7:brain:b85882 8:pill:b80e19 9:pill:17c87b 10:pill:a6b8b6 11:pill:d99516 12:droplet:14b882 13:droplet:087ada 14:droplet:b81117 15:droplet:9b3ae3',
        '57|0:diamond:1ab845 1:diamond:b80719 2:diamond:0867c4 3:diamond:1973e6 4:diamond:5e26b8 5:diamond:b87639 6:diamond:abbdbc 7:diamond:8da0b8 8:circle:15b849 9:circle:b8081a 10:circle:0868c4 11:circle:187bee 12:circle:6026b8 13:circle:c58238 14:circle:abbcba 15:circle:8e9fb8',
        '58|0:hammer:b84c6b 1:pin:a0b7b8 2:wrench:b83a4f 3:wrench:9fb5b8 4:brush:e0c769 5:brush:b85c60 6:shovel:b86e6d 7:pickaxe:b87583 8:shovel:b899a5 9:shovel:b85768 10:shovel:b84275 11:shovel:b85568 12:hammer:b8516a 13:pickaxe:b86361 14:droplets:0794f9 15:cooking-pot:8ea9b8',
        '59|0:shopping-bag:b86b39 1:shopping-bag:bc6c4b 2:shopping-bag:b87054 3:mountain:b88056 4:mountain:b87b4e 5:mountain:b86c49 6:mountain:b8625e 7:frame:b85167 8:frame:b87377 9:frame:8761b8 10:frame:b83d5c 11:mountain:b84571 12:fence:b87057 13:fence:b85d51 14:fence:b8545e 15:fence:b8545f',
        '60|0:rectangle-horizontal:9cb3b8 1:rectangle-horizontal:8ca7b8 2:rectangle-horizontal:b4c7c3 3:rectangle-horizontal:8facb8 4:rectangle-horizontal:c78326 5:rectangle-horizontal:db9d27 6:sparkle:d49734 7:sparkle:8990b8 8:hexagon:8b8cb8 9:hexagon:a6b4b8 10:hexagon:dc8721 11:hexagon:b87467 12:sparkles:c67d32 13:box:b85d5a 14:box:a2b8b3 15:box:e6aa27',
        '61|0:gem:e7484b 1:gem:d52e37 2:gem:e62d39 3:gem:f12c3a 4:gem:3411b8 5:gem:3517b8 6:gem:4045d0 7:gem:4049d2 8:gem:eab02a 9:gem:ebb22b 10:gem:d89315 11:gem:cd8307 12:gem:8237d2 13:gem:7d36cf 14:gem:9039dc 15:gem:983ae2',
        '62|0:gem:1ab871 1:gem:18b873 2:gem:16c07c 3:gem:15b97d 4:gem:3c7eb8 5:gem:4084b8 6:gem:509eb9 7:gem:519fb9 8:gem:b87667 9:gem:b84973 10:gem:b86864 11:gem:b86a64 12:gem:b81b96 13:gem:b81f95 14:gem:cf3ea6 15:gem:d140a7',
        '63|0:gem:aeb8b6 1:gem:aeb8b6 2:gem:b1b8b3 3:gem:b2b8b4 4:gem:b5b8b4 5:gem:b6b8b5 6:gem:b5b8b4 7:gem:b6b8b6 8:gem:ffff79 9:gem:ffff79 10:gem:ffff79 11:gem:ffff79 12:gem:5a5eb8 13:gem:5a5eb8 14:gem:5a5eb8 15:gem:5a5eb8'
    ];

}

/** What stands for a tile of the atlas of LDtk: a drawing and how it is turned, or a background alone. */
typedef LevelsLdtkIcon = {
    var name:Null<String>;
    var background:Null<String>;
    var color:String;
    /** Degrees clockwise, a multiple of 45. */
    var rotate:Int;
    var flipX:Bool;
    var flipY:Bool;
}
