# 音效與音樂來源

所有檔案都轉成 44.1 kHz；音效是 16-bit WAV，去掉開頭的靜音並把峰值調到 -3 dB。檔名有 `_alt` 的是備選，試聽後留下要用的即可。

## 自行生成

| 檔案 | 說明 |
|---|---|
| `sfx/rock_break.wav`、`sfx/rail_place.wav`、`sfx/rail_remove.wav`、`sfx/switch.wav` | 撞碎石頭、放下鐵軌、拆下鐵軌、壓到開關。由 `tools/make_sfx.py` 合成：`uv run --with numpy tools/make_sfx.py Assets/Audio/sfx`。原本借用其他音檔，2026-12-16 換成專屬音效。 |
| `music/bgm_mine_loop.ogg` | 背景音樂。A 小調、92 BPM、16 小節（約 41.7 秒），可無縫循環。由 `tools/make_bgm.py` 合成：`python tools/make_bgm.py bgm.wav`，再用 ffmpeg 轉成 ogg。 |

## 取自 Sonniss GDC Game Audio Bundle

原檔在 NAS 的 `/volume1/兔子茶會/Sonniss - GDC - Game Audio Bundle/`，下表每一筆都核對過存在（2026-12-09，SHA-256 與轉檔用的來源相同）。目錄 id 可以在素材庫網站上搜尋。

授權：這個合輯可以用在遊戲裡（含商用），由專案擁有者確認（2026-12-09）。

| 檔案 | 素材庫 | 原始檔名 | 目錄 id |
|---|---|---|---|
| `sfx/push.wav` | Shapeforms - Hit & Punch | IMPACT_LOW_THUD_10.wav | `60b68bb9959f6daa` |
| `sfx/push_alt.wav` | Gamemaster Audio -  Punch Sound Pack | punch_general_body_impact_03.wav | `a9129991342de8fb` |
| `sfx/charge.wav` | Gamemaster Audio - Magic and Spell Sounds | casting_charge_matter_grow_04.wav | `987e79bf20de5dd3` |
| `sfx/cart_roll.wav` | Sound Ex Machina - Rolling Objects | Wooden cart rolling on concrete 04.wav | `37cca501df46695b` |
| `sfx/cart_roll_alt.wav` | Sound Ex Machina - Rolling Objects | Metallic ball rolling on concrete 02.wav | `4ff2b07c168a8210` |
| `sfx/cart_roll_loop_alt.wav` | Hzandbits - Elegant Machines | Rotation,Metal,Shallow,Roll,Rattle,Loose,Churning,Steady,Loop.wav | `527c9236de6f3e29` |
| `sfx/cart_roll_alt2.wav` | Dramatic Cat - Horse Carriage - Draft Horse | VEHWagn_Wood Cart Roll On Stone Pavement In Courtyard 03_DRCA_HOCA_Kmr81i.wav | `19630bcf9fe27b42` |
| `sfx/cart_turn.wav` | SoundBits - Tiny Transitions | Whoosh_Source_MetalSqueak_01.wav | `f48027a29e61d12e` |
| `sfx/cart_stop.wav` | Sounds Great - Metal Elements | metal_pipe_hit_2.WAV | `f41e1742181188c8` |
| `sfx/cart_stop_alt1.wav` | SmartSoundFX - Impacts, Hits & Whooshes | IMPACT METAL Short Slam_03.wav | `0284fb4f99b7e69e` |
| `sfx/cart_stop_alt2.wav` | SoundBits - Just Impacts - Extension II | Metal_Jolt_Rattle_Scrape_52.wav | `8e729e807554a25a` |
| `sfx/gem_pickup.wav` | Rogue Waves - 8-Bit Legend | GAMEVideo_Gem Pick Up_Rogue Waves_8-Bit Legend_07.wav | `4488b25b0b2e85df` |
| `sfx/gem_pickup_alt1.wav` | Gamemaster Audio - Retro 8Bit Sounds | retro_collect_pickup_coin_03.wav | `bec6243fdcf5f85a` |
| `sfx/gem_pickup_alt2.wav` | Gamemaster Audio -  Fun Casual Sounds | collect_item_14.wav | `a2924dca25b4596b` |
| `sfx/level_clear.wav` | Noisecreations - ARCADIA | SFX-ARCADIA_GameFinish10.wav | `1dad73ba5ba7d044` |
| `sfx/level_clear_alt1.wav` | Impact Soundworks - Super FX 8 and 16-bit Video Game SFX | UI_Level_Up.wav | `681d6ad4f1c7e00b` |
| `sfx/level_clear_alt2.wav` | RYK-Sounds - Retro Game SFX | power up_level up-sound 2.wav | `2118efb8c65641e3` |
| `sfx/transition.wav` | Sound Spark LLC - Whooshes Impacts and Transitions | Whoosh_Fast_02.wav | `490a3bf07a93a414` |
| `sfx/transition_alt.wav` | David Dumais Audio - UI Menu | Transitions_Low_DDM16.wav | `70bdbfcba0c06396` |
| `sfx/push_fail.wav` | Cinematic Sound Design - UI Interaction Elements | Deny Muted.wav | `b6f97940f985a44c` |
| `sfx/push_fail_alt.wav` | CB_Sounddesign – ACTIVATION UI & HUD Sound Effects Library | Negative_Notification_25.wav | `43f72fe66379381b` |
| `sfx/footstep_1.wav` | PMSFX - STEPS Dirt & Gravel | PM_SDNG_Single_Step_Footstep_19.wav | `011779041ba92002` |
| `sfx/footstep_2.wav` | PMSFX - STEPS Dirt & Gravel | PM_SDNG_Single_Step_Footstep_46.wav | `046b9da08c699d31` |
| `music/amb_cave_drips_loop.ogg` | Soundrangers - Hydrology Bubbles and Splashes | cave_drips_05_30_loop.wav | `1695b2eb8a222b89` |
