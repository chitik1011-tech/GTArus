package com.gtarus.street;
import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.g3d.ModelInstance;
import com.badlogic.gdx.math.*;
import com.badlogic.gdx.utils.Array;

final class StreetLife {
 final StreetGame g;
 int page, debt, drinks, vapes, rolls, tokens, snacks;
 float due,ring,visit,phoneTime;
 boolean contacted;
 final Array<StreetGame.Walker> collectors=new Array<>();
 ModelInstance phone;
 final String[] shop={"Cigarettes x10 - 50","Beer - 40","Vape prop - 120","Rolled prop - 60","Fictional token - 100","Food - 25"};
 final int[] prices={50,40,120,60,100,25};
 StreetLife(StreetGame game){g=game;debt=g.prefs.getInteger("debt14",0);due=g.prefs.getFloat("debtDue14",0);drinks=g.prefs.getInteger("drinks14",0);vapes=g.prefs.getInteger("vapes14",0);rolls=g.prefs.getInteger("rolls14",0);tokens=g.prefs.getInteger("tokens14",0);snacks=g.prefs.getInteger("snacks14",0);if(g.assets.phone!=null)phone=g.assets.phone.instance();}
 void persist(){g.prefs.putInteger("debt14",debt).putFloat("debtDue14",due).putInteger("drinks14",drinks).putInteger("vapes14",vapes).putInteger("rolls14",rolls).putInteger("tokens14",tokens).putInteger("snacks14",snacks);}
 void open(int p){page=p;g.clearInput();}
 boolean touch(float x,float y){
  if(page==0){if(y>385&&x>=690&&x<825){open(1);return true;}if(y>385&&x>=185&&x<295){open(2);return true;}if(y>385&&x>=300&&x<430){open(3);return true;}return false;}
  if(x<245||x>715||y<50||y>370){page=0;return true;}
  int row=(int)((310-y)/40);if(y>310){page=0;return true;}if(row<0||row>=6)return true;
  if(page==1){if(row==0&&debt==0){debt=1200;due=180;contacted=false;g.money+=1000;g.say("Loan received: 1000 / repay 1200");Gdx.app.log("GTArus","LOAN_RECEIVED");}
   else if(row==1&&debt>0){if(g.money>=debt){g.money-=debt;debt=0;due=0;ring=0;visit=0;contacted=false;g.say("Debt repaid");}else g.say("Not enough money");}
   else if(row==2&&ring>0){ring=0;phoneTime=6;g.say("Collector: overdue payment");}else if(row==3)phoneTime=5;
  }else if(page==2){if(g.money<prices[row]){g.say("Not enough cash");return true;}g.money-=prices[row];switch(row){case 0:g.cigarettes+=10;break;case 1:drinks++;break;case 2:vapes++;break;case 3:rolls++;break;case 4:tokens++;break;case 5:snacks++;break;}g.say("Added to inventory");}
  else if(page==3){if(row==0){g.toggleSmoke();}else if(row==1&&drinks>0){drinks--;g.beerTime=3;g.smoke=false;g.effectTime=0;}else if(row==2&&vapes>0){g.say("Vape prop selected");}else if(row==3&&rolls>0){rolls--;g.say("Rolled prop selected");}else if(row==4&&tokens>0){tokens--;g.effectTime=3;g.effectGesture=0;g.partyTime=20;g.smoke=false;g.beerTime=0;g.say("Fictional effect");}else if(row==5&&snacks>0){snacks--;g.say("Snack used");}page=0;}
  g.save();return true;
 }
 void update(float dt){
  phoneTime=Math.max(0,phoneTime-dt);ring=Math.max(0,ring-dt);
  if(debt<=0)return;due-=dt;
  if(due<=0&&!contacted){contacted=true;ring=12;visit=18;g.say("Incoming call: collector");Gdx.app.log("GTArus","COLLECTOR_CALL");}
  if(contacted){visit-=dt;if(visit<=0){visit=45;arrive();}}
 }
 void arrive(){
  if(g.city==null||g.extras==null)return;
  for(StreetGame.Walker w:collectors){g.walkers.removeValue(w,true);}collectors.clear();
  Vector2 p=new Vector2();if(!g.extras.findPoint(p,g.pos.x,g.pos.z,10,35))return;
  StreetGame.Walker w=g.new Walker(p.x,p.y,"333b43");w.prevX=p.x;w.prevZ=p.y;w.route=g.city.recoveryRoad(p.x,p.y);if(w.route==null)return;w.routeT=MathUtils.clamp((p.x-w.route.x)*w.route.dx+(p.y-w.route.z)*w.route.dz,0,w.route.len);w.prevHeading=w.heading=MathUtils.atan2(g.pos.x-p.x,g.pos.z-p.y)*MathUtils.radiansToDegrees;w.waitTurn=8;g.walkers.add(w);collectors.add(w);g.say("Collector arrived / repay in PHONE");Gdx.app.log("GTArus","COLLECTOR_VISIT");
 }
 void drawPhone(){if(phone==null||phoneTime<=0||g.fallTime>0||g.mounted!=null)return;g.avatar.weaponPose(2,0);Vector3 a=g.avatar.gripAnchor();g.assets.phone.place(phone,a.x,a.y-.06f,a.z,g.yaw,75,0);g.opaque.add(phone);}
 void shapes(){g.panel(690,385,132,44);g.panel(185,385,110,44);g.panel(300,385,130,44);if(page!=0){g.panel(240,45,480,330);for(int i=0;i<6;i++)g.panel(255,270-i*40,450,36);}}
 void labels(){g.font.draw(g.sprites,ring>0?"CALL!":"PHONE",704,412);g.font.draw(g.sprites,"SHOP",198,412);g.font.draw(g.sprites,"BAG",319,412);if(page==0)return;
  g.font.draw(g.sprites,(page==1?"PHONE / CREDIT":page==2?"SHOP":"INVENTORY")+"  $"+g.money+"  [close]",255,352);
  String[] rows=page==1?new String[]{debt==0?"Borrow 1000":"Debt: "+debt+" / "+Math.max(0,(int)due)+"s","Repay debt","Answer call","Hold phone","Payment history: "+(debt==0?"clear":"pending")," "}:page==2?shop:new String[]{"Cigarettes: "+g.cigarettes,"Beer: "+drinks,"Vape props: "+vapes,"Rolled props: "+rolls,"Fictional tokens: "+tokens,"Food: "+snacks};
  for(int i=0;i<6;i++)g.font.draw(g.sprites,rows[i],270,295-i*40);
 }
}
