#!/usr/bin/python3
"""One synthetic MPRIS player on run.sh's private bus. Records explicit transport calls."""
import os
import sys
from pathlib import Path
from gi.repository import Gio, GLib

assert os.environ['DBUS_SESSION_BUS_ADDRESS'] == os.environ['DBUS_SYSTEM_BUS_ADDRESS']
assert Path(os.environ['XDG_RUNTIME_DIR']) == Path(__file__).parent / 'runtime'
name = sys.argv[1]
assert name in ('Radio', 'Library')
base = 'org.mpris.MediaPlayer2'
iface = base + '.Player'
path = '/org/mpris/MediaPlayer2'
v = GLib.Variant
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
props = {
    'Identity': v('s', name), 'DesktopEntry': v('s', name.lower()),
    'CanQuit': v('b', False), 'CanRaise': v('b', False), 'HasTrackList': v('b', False),
}
player = {
    'PlaybackStatus': v('s', 'Playing' if name == 'Radio' else 'Paused'),
    'CanPlay': v('b', True), 'CanPause': v('b', True), 'CanControl': v('b', True),
    'CanGoNext': v('b', name == 'Library'), 'CanGoPrevious': v('b', False), 'CanSeek': v('b', False),
    'Position': v('x', 1000000), 'Rate': v('d', 1.0), 'MinimumRate': v('d', 1.0), 'MaximumRate': v('d', 1.0),
    'Metadata': v('a{sv}', {'mpris:trackid': v('o', '/track/1'), 'xesam:title': v('s', f'{name} track'), 'xesam:artist': v('as', ['Test artist']), 'mpris:length': v('x', 90000000)})
}

def method(conn, sender, path, interface, member, args, reply):
    with Path(os.environ['XDG_CACHE_HOME'], 'media-calls').open('a') as log:
        print(name, member, file=log)
    if member in ('PlayPause', 'Play', 'Pause'):
        playing = player['PlaybackStatus'].unpack() == 'Playing'
        player['PlaybackStatus'] = v('s', 'Playing' if member == 'Play' or (member == 'PlayPause' and not playing) else 'Paused')
        bus.emit_signal(None, path, 'org.freedesktop.DBus.Properties', 'PropertiesChanged', v('(sa{sv}as)', (iface, {'PlaybackStatus': player['PlaybackStatus']}, [])))
    reply.return_value(None)

def export(interface, values, methods=()):
    props_xml = ''.join(f'<property name="{k}" type="{val.get_type_string()}" access="read"/>' for k, val in values.items())
    verbs = ''.join(f'<method name="{m}"/>' for m in methods)
    node = Gio.DBusNodeInfo.new_for_xml(f'<node><interface name="{interface}">{props_xml}{verbs}</interface></node>')
    bus.register_object(path, node.interfaces[0], method, lambda *args: values[args[-1]], None)

export(base, props)
export(iface, player, ('PlayPause', 'Play', 'Pause', 'Next', 'Previous'))
bus.call_sync('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'RequestName', v('(su)', (base + '.' + name, 0)), None, 0, 3000, None)
GLib.MainLoop().run()
