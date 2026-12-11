import unittest
from bridge import dispatch
class Fake:
 def __init__(self): self.calls=[]
 def call(self,op,args):
  self.calls.append((op,args))
  return {'groups':[{'group_id':'g1','title':'Room','secret':'hidden'}],'actors':[{'id':'a','runtime':'codex','env':'hidden'}],'events':[{'id':'e1','kind':'chat.message','by':'a','data':{'text':'ok','to':['user'],'secret':'hidden'}}],'event':{'id':'e1'}}
class BridgeTests(unittest.TestCase):
 def test_groups(self): self.assertNotIn('secret',dispatch(Fake(),'groups',{})['groups'][0])
 def test_history(self): self.assertEqual(dispatch(Fake(),'history',{'group':['g1']})['events'][0]['data'],{'text':'ok','to':['user']})
 def test_send(self):
  f=Fake();self.assertEqual(dispatch(f,'send',{},dict(group_id='g1',text='hi',to=['a'],mode='send',client_id='abc'))['event_id'],'e1');self.assertEqual(f.calls[0][1]['by'],'user')
 def test_invalid(self):
  with self.assertRaises(ValueError): dispatch(Fake(),'send',{},dict(group_id='g1',text='hi',to=['@all'],mode='request_reply',client_id='abc'))
if __name__=='__main__':unittest.main()
