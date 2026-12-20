#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
files=(scripts/*.sh tests/*.sh overlay/usr/local/bin/* overlay/usr/local/lib/cua-desktop/*)
for path in "${files[@]}"; do bash -n "$path"; done
shellcheck -x "${files[@]}"
# shellcheck source=overlay/usr/local/lib/cua-desktop/mode
source overlay/usr/local/lib/cua-desktop/mode
[[ $(choose_mode auto none '20QD') == local ]]
[[ $(choose_mode auto kvm 'Standard PC') == headless ]]
[[ $(choose_mode auto qemu 'Standard PC') == headless ]]
[[ $(choose_mode auto kvm CuaDesktopLocalTest) == local ]]
[[ $(choose_mode local kvm VM) == local ]]
[[ $(choose_mode headless none Laptop) == headless ]]
if choose_mode bogus none Laptop 2>/dev/null; then exit 1; fi
python3 - <<'PY'
from pathlib import Path
import configparser, re, yaml
lock = dict(line.split('=', 1) for line in Path('upstream.lock').read_text().splitlines() if '=' in line)
for k in ('MANIFEST','LAYER','DRIVER_SHA256'):
    assert re.fullmatch('[a-f0-9]{64}',lock[k]), k
for f in Path('overlay/etc/systemd').rglob('*.service'):
    unit = configparser.ConfigParser(interpolation=None)
    unit.read(f)
    cmd=unit['Service']['ExecStart'].split()[0]
    if cmd.startswith('/usr/local/lib/cua-desktop/'):
        assert (Path('overlay')/cmd[1:]).stat().st_mode & 0o111
cloud = Path('scripts/customize.sh').read_text().split("<<'CLOUD'\n")[1].split('\nCLOUD')[0]
config = yaml.safe_load(cloud)
assert config['system_info']['default_user']['name']=='cua'
assert config['ssh_pwauth'] is False and config['resize_rootfs'] is True
assert 'Hetzner' in config['datasource_list']
session=Path('overlay/usr/local/lib/cua-desktop/session').read_text()
assert 'cua-headless' not in session and 'cua-local' not in session
for name in ('viewer','vnc','novnc'):
    assert f'cua-{name}.service' in session
    assert 'ConditionPathExists=' not in Path(f'overlay/etc/systemd/user/cua-{name}.service').read_text()
for f in Path('.github/workflows').glob('*.yml'):
    assert yaml.safe_load(f.read_text())['jobs']
smoke = Path('overlay/usr/local/lib/cua-desktop/smoke').read_text()
compile(smoke.split("<<'PY'\n")[1].rsplit('\nPY',1)[0], 'smoke', 'exec')
print("Syntax, policy, mode selection and cloud-init checks passed")
PY
