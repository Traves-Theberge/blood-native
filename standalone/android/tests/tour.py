import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path

serial = sys.argv[1] if len(sys.argv) > 1 else os.getenv('ANDROID_SERIAL', 'emulator-5580')
if not serial.startswith('emulator-'):
    sys.exit('Use a test emulator')
out = Path(__file__).resolve().parents[3] / '.build/android/screens'
out.mkdir(parents=True, exist_ok=True)
app = 'dev.bloodnative.tour'

def adb(*args):
    return subprocess.check_output(['adb', '-s', serial, *args], timeout=35)

def snapshot(name):
    top = adb('shell', 'dumpsys', 'activity', 'activities').decode()
    if not any(app + '/' in line and 'ResumedActivity' in line for line in top.splitlines()):
        raise RuntimeError('Tour lost focus at ' + name)
    (out / (name + '.png')).write_bytes(adb('exec-out', 'screencap', '-p'))

def labels(check_controls=False):
    xml = adb('exec-out', 'uiautomator', 'dump', '/dev/tty')
    tree = ET.fromstring(xml[:xml.index(b'</hierarchy>') + 12])
    result = {}
    bounds = {}
    for item in tree.iter('node'):
        if item.get('package') == app and item.get('text'):
            a,b,c,d = map(int,re.findall(r'-?\d+', item.get('bounds')))
            bounds[item.get('text')] = (b,d)
            result[item.get('text')] = (str((a+c)//2), str((b+d)//2))
    if check_controls:
        types = ['O+', 'A+', 'B+', 'AB+', 'O-', 'A-', 'B-', 'AB-']
        if max(bounds[key][1] for key in types) > bounds['Show blood type'][0]:
            raise RuntimeError('Blood type buttons overlap the switch row')
    return result

def tap(point):
    adb('shell','input','tap',*point)
    time.sleep(0.55)

adb('shell','am','start','-W','-S','-n',app+'/.MainActivity')
time.sleep(3)
snapshot('cover')
tap(labels()['Explore demos'])
menu = labels()
snapshot('menu')
for page in 'LIQUID PULSE CARDS SPRINGS CONTROLS SHEETS TABS SCREENS HAPTICS LISTS FEED STYLE EVENTS VIDEO PLACES'.split():
    tap(menu[page])
    snapshot(page.lower())
    if page == 'CONTROLS':
        controls = labels(check_controls=True)
        tap(controls['A+'])
        if 'Blood type pending' in labels():
            raise RuntimeError('Blood type did not update')
        tap(controls['Reset'])
        if 'Blood type pending' not in labels():
            raise RuntimeError('Reset failed')
    adb('shell','input','keyevent','BACK')
    time.sleep(0.4)
    snapshot('returned-' + page.lower())
    if (out / (page.lower()+'.png')).read_bytes() == (out / ('returned-'+page.lower()+'.png')).read_bytes():
        raise RuntimeError('No change after back on ' + page)
    print('Opened and returned from',page,flush=True)
if 'CAMERA' not in labels():
    raise RuntimeError('Expected the menu after Back')
