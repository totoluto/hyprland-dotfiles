"""CalDAV transport. Only connect to the configured HTTPS origin."""
import base64
from http.client import HTTPSConnection
import re
from urllib.parse import urljoin, urlsplit, unquote
from xml.etree import ElementTree as XML

DAV = '{DAV:}'
CAL = '{urn:ietf:params:xml:ns:caldav}'
NS = 'xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav"'
KINDS = ('VEVENT', 'VTODO')


class Problem(Exception):
    pass


class Server:
    def __init__(self, url, user, password):
        self.origin = urlsplit(url)
        if self.origin.scheme != 'https' or not self.origin.hostname or self.origin.username is not None or not user or ':' in user:
            raise Problem('Enter an HTTPS CalDAV endpoint and username.')
        self.base = self.path(url, '/')
        self.auth = 'Basic ' + base64.b64encode(f'{user}:{password}'.encode()).decode()

    def path(self, href, parent):
        if not href or href.startswith('//'):
            raise Problem('Invalid DAV resource.')
        link = urlsplit(urljoin(self.origin._replace(path=parent).geturl(), href))
        if link.netloc != self.origin.netloc or link.scheme != 'https' or link.query or link.fragment:
            raise Problem('Use the direct HTTPS endpoint on the same server.')
        return link.path or '/'

    def request(self, method, path, body='', **headers):
        conn = HTTPSConnection(self.origin.hostname, self.origin.port, timeout=10)
        try:
            headers['Authorization'] = self.auth
            headers['Content-Type'] = 'text/calendar; charset=utf-8' if method == 'PUT' else 'application/xml; charset=utf-8'
            conn.request(method, path, body.encode(), headers)
            response = conn.getresponse()
            if response.status == 401:
                raise Problem('Sign-in rejected. Update the app password.')
            if response.status == 403:
                raise Problem('Permission denied. Check calendar access.')
            if response.status not in (200, 201, 204, 207):
                raise Problem(f'CalDAV HTTP {response.status}. Check the endpoint and retry.')
            data = response.read(16777217)
            if len(data) > 16777216:
                raise Problem('Calendar response exceeds 16 MiB.')
            return data
        finally:
            conn.close()

    def properties(self, path, names, depth=0, kind=None):
        prop = f'<d:prop>{names}</d:prop>'
        if kind:
            body = (f'<c:calendar-query {NS}>{prop}<c:filter><c:comp-filter name="VCALENDAR">'
                    f'<c:comp-filter name="{kind}"/></c:comp-filter></c:filter></c:calendar-query>')
        else:
            body = f'<d:propfind {NS}>{prop}</d:propfind>'
        data = self.request('REPORT' if kind else 'PROPFIND', path, body, Depth=str(depth))
        tree = XML.fromstring(data)
        if tree.tag != DAV+'multistatus':
            raise Problem('Not a CalDAV multistatus response.')
        for row in tree.findall(DAV+'response'):
            props = XML.Element('properties')
            for stat in row.findall(DAV+'propstat'):
                if ' 200 ' in stat.findtext(DAV+'status', ''):
                    props.extend(stat.findall(DAV+'prop/*'))
            if not len(props):
                raise Problem('Incomplete DAV response. Local items retained.')
            yield self.path(row.findtext(DAV+'href'), path), props

    def discover(self):
        names = '<d:current-user-principal/><c:calendar-home-set/>'
        _, props = next(self.properties(self.base, names))
        home = props.findtext(CAL+'calendar-home-set/'+DAV+'href')
        if not home:
            principal = self.path(props.findtext(DAV+'current-user-principal/'+DAV+'href'), self.base)
            _, props = next(self.properties(principal, names))
            home = props.findtext(CAL+'calendar-home-set/'+DAV+'href')
        names = ('<d:resourcetype/><d:displayname/><d:current-user-privilege-set/>'
                 '<c:supported-calendar-component-set/>')
        lists = {}
        for href, props in self.properties(self.path(home, self.base), names, 1):
            if props.find(DAV+'resourcetype/'+CAL+'calendar') is None:
                continue
            priv = props.find(DAV+'current-user-privilege-set')
            rights = {e.tag for e in priv.iter()} if priv is not None else set()
            full = bool(rights & {DAV+'all', DAV+'write'})
            supported = props.find(CAL+'supported-calendar-component-set')
            kinds = [k for k in KINDS if supported is None or any(c.get('name') == k for c in supported)]
            if kinds:
                path = href.rstrip('/') + '/'
                lists[path] = dict(name=props.findtext(DAV+'displayname') or unquote(path.split('/')[-2]),
                                   kinds=kinds, create=full or DAV+'bind' in rights,
                                   edit=full or DAV+'write-content' in rights, delete=full or DAV+'unbind' in rights)
        if not lists:
            raise Problem('No event calendars or task lists available.')
        return lists

    def fetch(self, path, kinds):
        found = {}
        for kind in kinds:
            for href, props in self.properties(path, '<d:getetag/><c:calendar-data/>', 1, kind):
                etag = props.findtext(DAV+'getetag', '')
                data = props.findtext(CAL+'calendar-data')
                leaf = unquote(href.removeprefix(path))
                if not href.startswith(path) or '/' in leaf or leaf in ('', '.', '..') or not data or not re.fullmatch(r'"[^"\r\n]+"', etag):
                    raise Problem('Missing calendar data, unsafe resource path or weak ETag.')
                found[href] = dict(collection=path, etag=etag, ics=data, kind=kind)
        return found

    def sync(self, state):
        from icalendar import Calendar
        lists = self.discover()
        objects = state['objects']
        for path, info in lists.items():
            remote = self.fetch(path, info['kinds'])
            for href, item in list(objects.items()):
                if item['collection'] != path or item['kind'] not in info['kinds']:
                    continue
                other = remote.pop(href, None)
                op = item.get('op')
                if not op or (op == 'delete' and not other):
                    if other:
                        objects[href] = other
                    else:
                        del objects[href]
                    continue
                # Reconcile an acknowledged write whose response was lost.
                if op != 'delete' and other and Calendar.from_ical(other['ics']).to_ical() == Calendar.from_ical(item['ics']).to_ical():
                    objects[href] = other
                    continue
                if 'conflict' in item or item.get('etag') != (other and other['etag']):
                    item['conflict'] = other
                    continue
                if not info[op]:
                    raise Problem('List is read-only. Pending changes kept.')
                condition = {'If-Match': item['etag']} if item.get('etag') else {'If-None-Match': '*'}
                if op == 'delete':
                    self.request('DELETE', href, **condition)
                    del objects[href]
                else:
                    self.request('PUT', href, item['ics'], **condition)
                    saved = self.fetch(path, [item['kind']]).get(href)
                    if not saved:
                        raise Problem('Write not confirmed. Retry sync.')
                    if Calendar.from_ical(saved['ics']).to_ical() != Calendar.from_ical(item['ics']).to_ical():
                        item['conflict'] = saved
                    else:
                        objects[href] = saved
            objects.update(remote)
        state['lists'] = lists
