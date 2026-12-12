package com.gtarus.street;
import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.g3d.ModelInstance;
import com.badlogic.gdx.math.*;
import com.badlogic.gdx.utils.Array;

final class StreetLife {
 final StreetGame g;
 int page, debt, drinks, vapes, rolls, tokens, snacks, sodas; int foodKind; float foodTime;
 float due,ring,visit,phoneTime;
 boolean contacted;
 final Array<StreetGame.Walker> collectors=new Array<>();
 ModelInstance phone,soda;
 final String[] shop={"Cigarettes x10 - 50","Beer - 40","Vape prop - 120","Rolled prop - 60","Fictional token - 100","Kirieshki - 25","Soda - 35"};
 final int[] prices={50,40,120,60,100,25,35};
 StreetLife(StreetGame game){g=game;debt=g.prefs.getInteger("debt14",0);due=g.prefs.getFloat("debtDue14",0);drinks=g.prefs.getInteger("drinks14",0);vapes=g.prefs.getInteger("vapes14",0);if(!g.prefs.getBoolean("starter-vape16",false)){vapes=Math.max(1,vapes);g.prefs.putBoolean("starter-vape16",true).putInteger("vapes14",vapes).flush();}rolls=g.prefs.getInteger("rolls14",0);tokens=g.prefs.getInteger("tokens14",0);snacks=g.prefs.getInteger("snacks14",0);sodas=g.prefs.getInteger("sodas15",0);}
 void persist(){g.prefs.putInteger("debt14",debt).putFloat("debtDue14",due).putInteger("drinks14",drinks).putInteger("vapes14",vapes).putInteger("rolls14",rolls).putInteger("tokens14",tokens).putInteger("snacks14",snacks).putInteger("sodas15",sodas);}
 void open(int p){page=p;g.clearInput();}
 boolean touch(float x,float y){
  if(page==0){if(y>385&&x>=690&&x<825){open(1);return true;}if(y>385&&x>=185&&x<295){open(2);return true;}if(y>385&&x>=300&&x<430){open(3);return true;}return false;}
  if(x<245||x>715||y<50||y>370){page=0;return true;}
  int row=(int)((310-y)/36);if(y>310){page=0;return true;}if(row<0||row>=7)return true;
  if(page==1){if(row==0&&debt==0){debt=1200;due=180;contacted=false;g.money+=1000;g.say("Loan received: 1000 / repay 1200");Gdx.app.log("GTArus","LOAN_RECEIVED");}
   else if(row==1&&debt>0){if(g.money>=debt){g.money-=debt;debt=0;due=0;ring=0;visit=0;contacted=false;g.say("Debt repaid");}else g.say("Not enough money");}
   else if(row==2&&ring>0){ring=0;phoneTime=6;g.say("Collector: overdue payment");}else if(row==3)phoneTime=5;
  }else if(page==2){if(g.money<prices[row]){g.say("Not enough cash");return true;}g.money-=prices[row];switch(row){case 0:g.cigarettes+=10;break;case 1:drinks++;break;case 2:vapes++;break;case 3:rolls++;break;case 4:tokens++;break;case 5:snacks++;break;case 6:sodas++;break;}g.say("Added to inventory");}
  else if(page==3){if(row==0){g.toggleSmoke();}else if(row==1&&drinks>0){drinks--;g.beerTime=3;g.smoke=false;g.effectTime=0;}else if(row==2&&vapes>0){g.say("Vape in inventory / cosmetic item");}else if(row==3&&rolls>0){rolls--;g.say("Rolled prop selected");}else if(row==4&&tokens>0){tokens--;g.effectTime=3;g.effectGesture=0;g.partyTime=20;g.smoke=false;g.beerTime=0;g.say("Fictional effect");}else if(row==5&&snacks>0){snacks--;consume(1);}else if(row==6&&sodas>0){sodas--;consume(2);}page=0;}
  g.save();return true;
 }
 void update(float dt){
  foodTime=Math.max(0,foodTime-dt);phoneTime=Math.max(0,phoneTime-dt);ring=Math.max(0,ring-dt);
  if(debt<=0)return;due-=dt;
  if(due<=0&&!contacted){contacted=true;ring=12;visit=18;g.say("Incoming call: collector");Gdx.app.log("GTArus","COLLECTOR_CALL");}
  if(contacted){visit-=dt;if(visit<=0){visit=45;arrive();}}
 }
 void arrive(){
  if(g.city==null||g.extras==null||g.indoors())return;
  for(StreetGame.Walker w:collectors){g.walkers.removeValue(w,true);}collectors.clear();
  Vector2 p=new Vector2();if(!g.extras.findPoint(p,g.pos.x,g.pos.z,10,35))return;
  StreetGame.Walker w=g.new Walker(p.x,p.y,"333b43");w.prevX=p.x;w.prevZ=p.y;w.route=g.city.recoveryRoad(p.x,p.y);if(w.route==null)return;w.routeT=MathUtils.clamp((p.x-w.route.x)*w.route.dx+(p.y-w.route.z)*w.route.dz,0,w.route.len);w.prevHeading=w.heading=MathUtils.atan2(g.pos.x-p.x,g.pos.z-p.y)*MathUtils.radiansToDegrees;w.waitTurn=8;g.walkers.add(w);collectors.add(w);g.say("Collector arrived / repay in PHONE");Gdx.app.log("GTArus","COLLECTOR_VISIT");
 }
 void consume(int kind){foodKind=kind;foodTime=kind==1?3.6f:3.0f;g.smoke=false;g.beerTime=g.effectTime=0;phoneTime=0;g.say(kind==1?"Eating Kirieshki":"Drinking soda");Gdx.app.log("GTArus",kind==1?"SNACK_EAT":"SODA_DRINK");}
 void drawFood(){if(foodTime<=0||g.fallTime>0||g.mounted!=null&&!g.mounted.scooter)return;float gesture=foodKind==1?Math.max(0,MathUtils.sin((3.6f-foodTime)*5)):MathUtils.clamp(Math.min((3-foodTime)*2,foodTime*2),0,1);if(foodKind==1){g.avatar.faceGesture(0,gesture);}else{g.avatar.drinkArm(gesture);StreetAssets.Asset asset=g.assets.optional(StreetAssets.OptionalModel.SODA);if(asset!=null){if(soda==null)soda=asset.instance();Vector3 hand=g.avatar.gripAnchor();Vector3 dir=g.avatar.mouthWorld().sub(hand).nor();soda.transform.setToTranslation(hand).rotate(new Quaternion().setFromCross(Vector3.Y,new Vector3(0,1,0).lerp(dir,gesture).nor())).scl(asset.scale).translate(-asset.center.x,-asset.center.y,-asset.center.z);g.opaque.add(soda);}}}
 void drawPhone(){if(phoneTime<=0||g.fallTime>0||g.mounted!=null)return;StreetAssets.Asset asset=g.assets.optional(StreetAssets.OptionalModel.PHONE);if(asset==null)return;if(phone==null)phone=asset.instance();g.avatar.weaponPose(2,0);Vector3 a=g.avatar.gripAnchor();asset.place(phone,a.x,a.y-.06f,a.z,g.yaw,75,0);g.opaque.add(phone);}
 void shapes(){g.panel(690,385,132,44);g.panel(185,385,110,44);g.panel(300,385,130,44);if(page!=0){g.ui.setColor(.025f,.045f,.06f,1);g.ui.rect(240,45,480,330);for(int i=0;i<7;i++)g.panel(255,274-i*36,450,33);}}
 void labels(){g.font.draw(g.sprites,ring>0?"CALL!":"PHONE",704,412);g.font.draw(g.sprites,"SHOP",198,412);g.font.draw(g.sprites,"BAG",319,412);if(page==0)return;
  g.font.draw(g.sprites,(page==1?"PHONE / CREDIT":page==2?"SHOP":"INVENTORY")+"  $"+g.money+"  [close]",255,352);
  String[] rows=page==1?new String[]{debt==0?"Borrow 1000":"Debt: "+debt+" / "+Math.max(0,(int)due)+"s","Repay debt","Answer call","Hold phone","Payment history: "+(debt==0?"clear":"pending")," "}:page==2?shop:new String[]{"Cigarettes: "+g.cigarettes,"Beer: "+drinks,"Vape props: "+vapes,"Rolled props: "+rolls,"Fictional tokens: "+tokens,"Kirieshki: "+snacks,"Soda: "+sodas};
  for(int i=0;i<rows.length;i++)g.font.draw(g.sprites,rows[i],270,298-i*36);
 }
}
