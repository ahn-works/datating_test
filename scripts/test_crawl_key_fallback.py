import importlib.util, pathlib, sys, types
for name in ('google', 'google.oauth2', 'google.auth', 'google.auth.transport', 'google.auth.transport.requests'):
    sys.modules.setdefault(name, types.ModuleType(name))
sys.modules['google.oauth2'].service_account = types.SimpleNamespace()
sys.modules['google.auth.transport.requests'].Request = object
spec = importlib.util.spec_from_file_location('crawl', pathlib.Path(__file__).parent / 'crawl_naver_regional_places.py')
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)

def fake(fields):
    m.request_json = lambda url, headers, body=None, method=None: {'fields': fields}
    return m.keys_from_firestore('b', {})

s = lambda v: {'stringValue': v}
assert fake({'naverApihubClientId': s('a'), 'naverApihubClientSecret': s('b')}) == ('a', 'b')
assert fake({'naverClientId': s('c'), 'naverClientSecret': s('d')}) == ('c', 'd')
assert fake({'naverApihubClientId': s('a')}) == ('', '')
def boom(*a, **k): raise OSError('x')
m.request_json = boom
assert m.keys_from_firestore('b', {}) == ('', '')
print('ok')
