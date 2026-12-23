import os
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import settings  # noqa: E402

CONF = '''[Bottle]
"WindowsVersion" = "win11"
;; "CX_GRAPHICS_BACKEND" = "comment"
[EnvironmentVariables]
"WINEMSYNC" = "1"
"CX_GRAPHICS_BACKEND" = "d3dmetal"
[Other]
"X" = "1"
'''

VDF = '''"UserLocalConfigStore"
{
	"Software"
	{
		"Valve"
		{
			"Steam"
			{
				"apps"
				{
					"10"
					{
						"LaunchOptions"		"-other"
					}
					"4150720"
					{
						"cloud"
						{
							"last_sync_state"		"synchronized"
						}
						"Playtime"		"190"
%s					}
				}
			}
		}
	}
	"Name"		"日本語 \\"quoted\\""
}
'''


class Settings(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.b = os.path.join(self.tmp.name, "My [Steam] Bottle")
        self.state = os.path.join(self.tmp.name, "state/s.json")
        self.conf = os.path.join(self.b, "cxbottle.conf")
        self.vdf = os.path.join(self.b, "drive_c/Program Files (x86)/Steam/userdata/1/config/localconfig.vdf")
        self.ini = os.path.join(self.b, "drive_c/users/crossover/AppData/Local", settings.GAME,
                                "Saved/Config/Windows/Engine.ini")
        os.makedirs(os.path.join(self.b, "drive_c/users/Public"))
        settings.write(self.conf, CONF)
        settings.write(self.vdf, VDF % "")
        settings.write(self.ini, "[Core.System]\r\nPaths=../../../Engine/Content\r\n")

    def tearDown(self):
        self.tmp.cleanup()

    def run_it(self, *args):
        subprocess.run([sys.executable, os.path.join(ROOT, "scripts/settings.py"), *args],
                       check=True, stdout=subprocess.DEVNULL)

    def files(self):
        return [settings.read(p) for p in (self.conf, self.vdf, self.ini)]

    def test_apply_twice_then_restore(self):
        before = self.files()
        for _ in range(2):
            self.run_it("apply", self.b, self.state, "--plugins", "/Users/a b/gst/gstreamer-1.0")
        conf, vdf, ini = self.files()
        self.assertIn('"CX_GRAPHICS_BACKEND" = "dxmt"\n', conf)
        self.assertEqual(conf.count("GST_PLUGIN_PATH"), 1)
        self.assertLess(conf.index("GST_PLUGIN_PATH"), conf.index("[Other]"))
        self.assertEqual(vdf.count('"LaunchOptions"\t\t"-dx11"'), 1)
        self.assertEqual(vdf.count('"OverlayAppEnable"\t\t"0"'), 1)
        self.assertIn('"-other"', vdf)
        self.assertIn('"DXMT_ENABLE_NVEXT" = "0"', conf)
        self.assertTrue(ini.startswith(settings.METADATA + "\r\n"))
        self.assertEqual(ini.count("METADATA"), 1)
        self.assertEqual(ini.count(settings.CVAR + "=1\r\n"), 2)
        self.assertFalse(os.path.exists(os.path.join(self.b, "drive_c/users/Public/AppData")))
        self.run_it("restore", self.b, self.state)
        after = self.files()
        self.assertEqual(after[:2], before[:2])
        self.assertNotIn(settings.CVAR, after[2])
        self.assertIn(before[2], after[2])

    def test_keeps_other_launch_options(self):
        settings.write(self.vdf, VDF % '\t\t\t\t\t\t"LaunchOptions"\t\t"-windowed"\n')
        before = self.files()[1]
        self.run_it("apply", self.b, self.state)
        self.assertIn('"-windowed -dx11"', self.files()[1])
        self.run_it("restore", self.b, self.state)
        self.assertEqual(self.files()[1], before)

    def test_upgrade_from_first_version(self):
        """初版で入れたあと、ゲームが Engine.ini を空にし、オーバーレイがオンの状態から直す。"""
        settings.write(self.vdf, VDF % '\t\t\t\t\t\t"LaunchOptions"\t\t"-dx11"\n\t\t\t\t\t\t"OverlayAppEnable"\t\t"1"\n')
        ident = "\t".join(("vdf", self.vdf, "", "LaunchOptions"))
        settings.write(self.state, settings.json.dumps({ident: {"old": None, "new": "-dx11"}}))
        os.remove(self.ini)
        self.run_it("apply", self.b, self.state)
        self.assertIn('"OverlayAppEnable"\t\t"0"', self.files()[1])
        self.assertIn(settings.CVAR + "=1", self.files()[2])
        self.run_it("restore", self.b, self.state)
        self.assertIn('"OverlayAppEnable"\t\t"1"', self.files()[1])
        self.assertNotIn("-dx11", self.files()[1])

    def test_restore_keeps_later_user_changes(self):
        self.run_it("apply", self.b, self.state)
        settings.write(self.conf, self.files()[0].replace('"dxmt"', '"dxvk"'))
        self.run_it("restore", self.b, self.state)
        self.assertIn('"CX_GRAPHICS_BACKEND" = "dxvk"', self.files()[0])

    def test_game_not_in_steam_config(self):
        settings.write(self.vdf, (VDF % "").replace("4150720", "99"))
        before = self.files()[1]
        self.run_it("apply", self.b, self.state)
        self.assertEqual(self.files()[1], before)


if __name__ == "__main__":
    unittest.main()
