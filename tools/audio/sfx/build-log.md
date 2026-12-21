# Build-Log SFX (T-0031)

Erzeugt von `tools/audio/sfx/build_all.py`; Messung an der dekodierten OGG-Datei.
RMS ueber die aktive Laenge (Huellkurve hoechstens 40 dB unter dem Peak). LUFS nur ab 0,4 s.
Handy = Energieanteil zwischen 250 Hz und 6 kHz. Limiter = groesste Pegelreduktion im Rezept.

| Datei | Kl. | Laenge s | Peak dBFS | RMS dBFS | LUFS | Handy % | Limiter dB | kB | Hash | Befund |
|---|---|---|---|---|---|---|---|---|---|---|
| amb_01_waelder_tag.ogg | F | 40.00 | -14.0 | -28.3 | -26.2 | 51 | 0.0 | 554.8 | ad271eb492540b2d | OK |
| sfx_c_treffer_nah_01.ogg | C | 0.42 | -3.5 | -18.1 | -20.1 | 89 | 1.9 | 7.4 | d7753cc7d534a939 | OK |
| sfx_c_treffer_nah_02.ogg | C | 0.42 | -3.7 | -18.1 | -20.1 | 83 | 0.6 | 7.4 | f49f8ef7edf27d58 | OK |
| sfx_c_treffer_nah_03.ogg | C | 0.42 | -3.5 | -18.1 | -19.7 | 91 | 4.6 | 7.4 | 6554091d98a9db01 | OK |
| sfx_c_treffer_fern_01.ogg | C | 0.47 | -3.2 | -18.2 | -19.3 | 99 | 6.0 | 6.1 | d514b2a709ea7ae7 | OK |
| sfx_c_treffer_fern_02.ogg | C | 0.47 | -3.2 | -18.1 | -18.9 | 99 | 5.8 | 6.2 | ef33a3bb388ac29d | OK |
| sfx_c_treffer_fern_03.ogg | C | 0.47 | -3.5 | -18.1 | -19.2 | 99 | 5.7 | 6.0 | c9f73d287c337a92 | OK |
| sfx_c_magie_01.ogg | C | 0.97 | -5.4 | -17.9 | -18.6 | 100 | -0.0 | 13.1 | 10e07bf8d94f6e56 | OK |
| sfx_c_magie_02.ogg | C | 0.97 | -3.5 | -17.9 | -17.9 | 100 | -0.0 | 13.0 | a74bf765dbd325ad | OK |
| sfx_c_magie_03.ogg | C | 0.97 | -3.4 | -18.0 | -17.9 | 100 | 0.7 | 13.1 | c7c1115608c3c44b | OK |
| sfx_a_treffer_erhalten_01.ogg | A | 0.37 | -6.3 | -20.0 | - | 95 | 0.1 | 5.6 | 35b2a424be1340db | OK |
| sfx_a_treffer_erhalten_02.ogg | A | 0.37 | -6.5 | -19.9 | - | 92 | -0.0 | 5.6 | 57712262994e4346 | OK |
| sfx_a_treffer_erhalten_03.ogg | A | 0.37 | -6.7 | -19.9 | - | 97 | -0.0 | 5.7 | dc7aa6f9a9d3e4d9 | OK |
| sfx_a_treffer_erhalten_04.ogg | A | 0.37 | -6.7 | -20.0 | - | 94 | -0.0 | 5.6 | 0ba788ff2250d150 | OK |
| sfx_d_telegraph_flaeche_01.ogg | D | 0.97 | -5.7 | -16.0 | -17.6 | 100 | -0.0 | 9.7 | c269a61d134557da | OK |
| sfx_d_telegraph_linie_01.ogg | D | 1.02 | -2.4 | -16.0 | -15.3 | 99 | 0.6 | 13.3 | 0691ba25333ef327 | OK |
| sfx_d_telegraph_einzel_01.ogg | D | 0.77 | -2.4 | -16.1 | -15.5 | 99 | 4.7 | 7.9 | 10651e14948ec76c | OK |
| sfx_c_gegner_tod_01.ogg | C | 0.52 | -3.6 | -18.0 | -20.0 | 75 | 0.3 | 8.1 | 66dd8a3c0161c5cd | OK |
| sfx_c_gegner_tod_02.ogg | C | 0.52 | -4.6 | -18.0 | -19.2 | 83 | -0.0 | 8.4 | 8474bd159ce03c05 | OK |
| sig_boss_stinger_01.ogg | E | 2.87 | -1.2 | -14.1 | -15.6 | 31 | 4.3 | 28.9 | 457748a9dbb760f7 | OK |
| sig_boss_stinger_02.ogg | E | 2.87 | -1.1 | -14.1 | -15.3 | 38 | 3.9 | 29.5 | bef48f16a087e57d | OK |
| sig_boss_stinger_03.ogg | E | 2.87 | -1.1 | -14.1 | -14.9 | 44 | 3.5 | 30.0 | 82c50d73915ca320 | OK |
| sfx_a_sammeln_holz_01.ogg | A | 0.42 | -6.4 | -20.1 | -22.2 | 90 | 3.7 | 5.9 | 4eeae5a97960c489 | OK |
| sfx_a_sammeln_holz_02.ogg | A | 0.42 | -6.2 | -20.1 | -22.3 | 83 | 3.3 | 6.2 | 2800159999734915 | OK |
| sfx_a_sammeln_holz_03.ogg | A | 0.42 | -6.3 | -20.1 | -22.2 | 95 | 4.6 | 6.0 | 042db25e60f8f463 | OK |
| sfx_a_sammeln_holz_04.ogg | A | 0.42 | -6.3 | -20.1 | -22.2 | 87 | 4.9 | 6.2 | 33912f81803bf77c | OK |
| sfx_a_sammeln_erz_01.ogg | A | 0.47 | -6.3 | -20.0 | -21.3 | 82 | 5.9 | 6.5 | 12e2b46b2d5ab706 | OK |
| sfx_a_sammeln_erz_02.ogg | A | 0.47 | -6.2 | -20.0 | -21.4 | 82 | 5.6 | 6.5 | 6ede0caea2e334ac | OK |
| sfx_a_sammeln_erz_03.ogg | A | 0.47 | -6.2 | -20.0 | -21.1 | 82 | 5.0 | 6.4 | 18c51d05fd0de641 | OK |
| sfx_a_sammeln_erz_04.ogg | A | 0.47 | -6.3 | -20.0 | -21.3 | 82 | 6.0 | 6.5 | 6ececb4a9f9c0a31 | OK |
| sfx_a_sammeln_kraut_01.ogg | A | 0.44 | -6.2 | -20.4 | -18.9 | 91 | 2.9 | 7.3 | c49b33b5c4ef69bb | OK |
| sfx_a_sammeln_kraut_02.ogg | A | 0.44 | -6.8 | -20.4 | -18.9 | 91 | 1.8 | 7.4 | 2921518189fe3aa1 | OK |
| sfx_a_sammeln_kraut_03.ogg | A | 0.44 | -6.3 | -20.3 | -18.8 | 91 | 2.8 | 7.3 | 8d6ec873be17b314 | OK |
| sfx_a_sammeln_kraut_04.ogg | A | 0.44 | -6.8 | -20.4 | -18.8 | 91 | 4.2 | 7.2 | 6acbad9970784e6a | OK |
| sfx_a_sammeln_kristall_01.ogg | A | 0.52 | -7.1 | -20.0 | -19.8 | 100 | -0.0 | 6.2 | c66f9adf269d67ab | OK |
| sfx_a_sammeln_kristall_02.ogg | A | 0.52 | -7.0 | -20.0 | -19.1 | 99 | -0.0 | 6.3 | 6f3f41da9547766c | OK |
| sfx_a_sammeln_kristall_03.ogg | A | 0.52 | -6.1 | -19.9 | -18.5 | 98 | -0.0 | 6.2 | f8893582c4dc3fe9 | OK |
| sfx_a_sammeln_kristall_04.ogg | A | 0.52 | -6.9 | -20.0 | -18.2 | 97 | -0.0 | 6.1 | 134de433c02a8caf | OK |
| sfx_c_werkbank_kern_01.ogg | C | 0.62 | -3.3 | -18.0 | -17.4 | 95 | 0.9 | 6.9 | b9d81fedb0a3089a | OK |
| sfx_c_werkbank_kern_02.ogg | C | 0.62 | -3.4 | -18.1 | -17.7 | 95 | 2.2 | 6.6 | 5b168ae5f99a7e1e | OK |
| sfx_c_werkbank_kern_03.ogg | C | 0.62 | -3.3 | -18.0 | -17.2 | 94 | 1.5 | 6.7 | ab36a92414e8a937 | OK |
| sfx_c_werkbank_zone_01.ogg | C | 0.42 | -3.3 | -18.0 | -18.4 | 69 | 0.4 | 5.4 | a86b4166145cd96d | OK |
| sfx_c_werkbank_zone_02.ogg | C | 0.42 | -3.4 | -18.0 | -18.5 | 68 | 2.0 | 5.4 | 655d128445c7a4af | OK |
| sfx_c_werkbank_zone_03.ogg | C | 0.42 | -3.3 | -18.0 | -18.4 | 68 | 1.6 | 5.4 | 4720c39db7688b2e | OK |
| sfx_b_werkbank_fehl_01.ogg | B | 0.30 | -7.4 | -21.9 | - | 81 | -0.0 | 6.3 | 9a768d020efd5241 | OK |
| sfx_b_werkbank_takt_01.ogg | Bq | 0.14 | -11.9 | -25.9 | - | 100 | -0.0 | 4.4 | 232e94bb675e2a25 | OK |
| sfx_b_kauf_01.ogg | B | 0.30 | -9.4 | -22.0 | - | 98 | -0.0 | 5.8 | e2d4058e94012070 | OK |
| sfx_b_verkauf_01.ogg | B | 0.30 | -9.5 | -22.0 | - | 98 | -0.0 | 6.4 | 7b6121b2699a6687 | OK |
| sfx_b_fenster_auf_01.ogg | Bq | 0.22 | -14.8 | -26.1 | - | 99 | -0.0 | 5.9 | 818910607bed173a | OK |
| sfx_b_fenster_zu_01.ogg | Bq | 0.20 | -15.2 | -26.1 | - | 100 | -0.0 | 5.6 | 0b9d7eecfea7fc8d | OK |
| sfx_b_ressource_fehlt_01.ogg | Bq | 0.28 | -16.4 | -25.9 | - | 93 | -0.0 | 5.0 | 61bd65bf538938e6 | OK |
| sig_levelup.ogg | E | 2.62 | -1.0 | -14.0 | -12.4 | 100 | 3.1 | 20.8 | 3716758774fb532c | OK |
| sfx_c_skill_rang_01.ogg | C | 0.82 | -7.3 | -17.9 | -17.3 | 100 | -0.0 | 7.5 | 79565d410cb5949b | OK |

Summe: 53 Dateien, 1001 kB.

Loop-Naht amb_01_waelder_tag.ogg: Sprung 0.13x (Grenze 3x)
