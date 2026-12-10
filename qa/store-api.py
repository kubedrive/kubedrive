from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
import json, time,threading,sys
from pathlib import Path
class H(BaseHTTPRequestHandler):
 def log_message(self,*a): pass
 def do_GET(self):
  path=self.path.split('?')[0];group='v1' if not path.startswith('/apis/') else 'apps/v1'
  obj={'apiVersion':group,'kind':'List','metadata':{'resourceVersion':'1'},'items':[]}
  if path=='/version':obj={'major':'1','minor':'37','gitVersion':'v1.37.0','platform':'linux/amd64'}
  elif path=='/api':obj={'apiVersion':'v1','kind':'APIVersions','versions':['v1'],'serverAddressByClientCIDRs':[]}
  elif path=='/apis':obj={'apiVersion':'v1','kind':'APIGroupList','groups':[]}
  elif path=='/api/v1':obj={'groupVersion':'v1','resources':[{'name':k,'kind':v,'namespaced':k=='pods','verbs':['get','list','watch']} for k,v in [('pods','Pod'),('namespaces','Namespace'),('nodes','Node')]]}
  elif path.endswith('/namespaces'):obj.update(kind='NamespaceList',items=[{'apiVersion':'v1','kind':'Namespace','metadata':{'name':'shop','uid':'demo-shop'}}])
  pod={'apiVersion':'v1','kind':'Pod','metadata':{'name':'inventory','namespace':'shop','uid':'demo-inventory','resourceVersion':'1','creationTimestamp':'2026-12-10T10:00:00Z'},'spec':{'containers':[{'name':'app','image':'example.invalid/inventory'}]},'status':{'phase':'Running','containerStatuses':[{'name':'app','image':'inventory','imageID':'demo','ready':False,'restartCount':2,'state':{'waiting':{'reason':'CrashLoopBackOff'}},'lastState':{'terminated':{'exitCode':1,'reason':'Error'}}}]}}
  if path.endswith('/pods'):obj.update(kind='PodList',items=[pod])
  if path.endswith('/pods/inventory'):obj=pod
  if 'watch=true' in self.path:
   self.send_response(200);self.send_header('Content-Type','application/json');self.end_headers();time.sleep(55);return
  if path.endswith('/log'):
   prev='previous=true' in self.path
   data=b'2026-12-10T10:00:00Z FATAL lookup inventory-db.shop: no such host\n' if prev else b'2026-12-10T10:00:01Z starting inventory\n'
   self.send_response(200);self.send_header('Content-Type','text/plain');self.send_header('Content-Length',str(len(data)));self.end_headers();self.wfile.write(data);return
  data=json.dumps(obj).encode();self.send_response(200);self.send_header('Content-Type','application/json');self.send_header('Content-Length',str(len(data)));self.end_headers();self.wfile.write(data)
ThreadingHTTPServer.request_queue_size = 256
ports=[]
for i in range(4):
 srv=ThreadingHTTPServer(('127.0.0.1',0),H);threading.Thread(target=srv.serve_forever,daemon=True).start()
 ports.append(srv.server_port)
Path(sys.argv[1]).write_text(json.dumps(ports))
threading.Event().wait()
