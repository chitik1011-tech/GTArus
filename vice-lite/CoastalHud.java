package com.revc.game;
import android.content.Context;
import android.graphics.*;
import android.view.View;
// Noninteractive overlay: the SDL surface receives every touch.
public final class CoastalHud extends View {
    private final Paint p=new Paint(Paint.ANTI_ALIAS_FLAG);
    public CoastalHud(Context context){super(context);setClickable(false);setFocusable(false);}
    private void button(Canvas c,float x,float y,float r,String label){
        p.setColor(0x35000000);p.setStyle(Paint.Style.FILL);c.drawCircle(x,y,r,p);
        p.setColor(0x88FFFFFF);p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(Math.max(1,r*.045f));c.drawCircle(x,y,r,p);
        p.setStyle(Paint.Style.FILL);p.setColor(0xDDEEEEEE);p.setTextAlign(Paint.Align.CENTER);p.setTypeface(Typeface.create("sans-serif-medium",Typeface.NORMAL));p.setTextSize(r*.40f);c.drawText(label,x,y-(p.ascent()+p.descent())*.5f,p);
    }
    @Override protected void onDraw(Canvas c){
        super.onDraw(c);float w=getWidth(),h=getHeight(),r=h*.066f;
        p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(h*.004f);p.setColor(0x66FFFFFF);c.drawCircle(w*.13f,h*.76f,h*.13f,p);p.setStyle(Paint.Style.FILL);p.setColor(0x38FFFFFF);c.drawCircle(w*.13f,h*.76f,h*.052f,p);
        button(c,w*.925f,h*.84f,r*1.25f,"GAS");
        button(c,w*.78f,h*.84f,r,"BRAKE");
        button(c,w*.925f,h*.57f,r,"HOP");
        button(c,w*.925f,h*.34f,r,"RIDE");
        button(c,w*.925f,h*.13f,r,"CAM");
        button(c,w*.065f,h*.10f,r,"BEER");
        button(c,w*.195f,h*.10f,r,"SMOKE");
        button(c,w*.325f,h*.10f,r,"ITEM");
        button(c,w*.455f,h*.10f,r,"HIT");
    }
}
