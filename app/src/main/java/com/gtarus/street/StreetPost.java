package com.gtarus.street;
import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.*;
import com.badlogic.gdx.graphics.g2d.SpriteBatch;
import com.badlogic.gdx.graphics.glutils.FrameBuffer;
import com.badlogic.gdx.graphics.glutils.ShaderProgram;
import com.badlogic.gdx.math.Matrix4;

final class StreetPost {
 final SpriteBatch batch=new SpriteBatch();
 final ShaderProgram extract,blur,combine;
 final Matrix4 projection=new Matrix4();
 FrameBuffer fbo,bright,temp;
 int width,height;
 static final String VERT="attribute vec4 a_position; attribute vec2 a_texCoord0; uniform mat4 u_projTrans; varying vec2 uv; void main(){uv=a_texCoord0;gl_Position=u_projTrans*a_position;}";
 static final String PRE="#ifdef GL_ES\nprecision mediump float;\n#endif\nvarying vec2 uv; uniform sampler2D u_texture; ";
 ShaderProgram shader(String code){ShaderProgram p=new ShaderProgram(VERT,PRE+code);if(!p.isCompiled())throw new IllegalStateException(p.getLog());return p;}
 StreetPost(){
  extract=shader("void main(){vec3 c=texture2D(u_texture,uv).rgb; float l=max(max(c.r,c.g),c.b);float k=smoothstep(.72,1.0,l);gl_FragColor=vec4(c*k*.55,1.0);}");
  blur=shader("uniform vec2 u_dir; void main(){vec3 c=texture2D(u_texture,uv).rgb*.227027; c+=(texture2D(u_texture,uv+u_dir*1.384615).rgb+texture2D(u_texture,uv-u_dir*1.384615).rgb)*.316216;c+=(texture2D(u_texture,uv+u_dir*3.230769).rgb+texture2D(u_texture,uv-u_dir*3.230769).rgb)*.070270;gl_FragColor=vec4(c,1.0);}");
  combine=shader("uniform sampler2D u_bloom;uniform vec2 u_pan;uniform float u_speed;uniform float u_glow;uniform float u_day;uniform float u_fx;uniform float u_smoke;uniform float u_time;uniform vec2 u_sun;void main(){vec2 offset=uv-vec2(.5);float r=length(offset);vec2 p=uv+offset*sin(r*14.0-u_time*1.6)*u_fx*.026;vec2 radial=(p-vec2(.5,.52))*(u_speed+u_fx*.04+u_smoke*.008);vec2 v=radial+u_pan;vec3 c=vec3(0.0);for(int i=0;i<5;i++){float k=float(i)/4.0;c+=texture2D(u_texture,clamp(p-v*k,.001,.999)).rgb;}c/=5.0;vec2 rayUv=uv;vec2 rayStep=(u_sun-uv)*.055;vec3 shafts=vec3(0.0);float rayDecay=.88;for(int ri=0;ri<8;ri++){rayUv+=rayStep;vec3 sampleColor=texture2D(u_texture,clamp(rayUv,.001,.999)).rgb;float bright=max(max(sampleColor.r,sampleColor.g),sampleColor.b);shafts+=sampleColor*smoothstep(.72,.98,bright)*rayDecay;rayDecay*=.82;}c+=shafts*.035*u_day;vec2 split=offset*u_fx*.012;vec3 fringe=vec3(texture2D(u_texture,clamp(p+split,.001,.999)).r,c.g,texture2D(u_texture,clamp(p-split,.001,.999)).b);c=mix(c,fringe,u_fx*.60);c+=texture2D(u_bloom,uv).rgb*u_glow;c=pow(max(c,vec3(0.0)),vec3(mix(1.0,.73,u_day)));float lum=dot(c,vec3(.2126,.7152,.0722));c=mix(vec3(lum),c,mix(1.0,1.18,u_day));c=mix(c,c*vec3(.86,.95,1.20),u_fx*.32);c=mix(c,vec3(dot(c,vec3(.299,.587,.114))),u_smoke*.18);c=clamp(c,0.0,1.0);vec2 d=(uv-.5)*vec2(1.05,.82);float vignette=1.0-(.055+u_fx*.20+u_smoke*.12)*smoothstep(.25,.68,length(d));gl_FragColor=vec4(c*vignette,1.0);}");
 }
 FrameBuffer buffer(int w,int h,boolean depth){FrameBuffer b=new FrameBuffer(Pixmap.Format.RGBA8888,w,h,depth);b.getColorBufferTexture().setFilter(Texture.TextureFilter.Linear,Texture.TextureFilter.Linear);return b;}
 void begin(float scale){
  int w=Math.max(2,(int)(Gdx.graphics.getBackBufferWidth()*scale)),h=Math.max(2,(int)(Gdx.graphics.getBackBufferHeight()*scale));
  if(fbo==null||w!=width||h!=height){if(fbo!=null){fbo.dispose();bright.dispose();temp.dispose();}width=w;height=h;fbo=buffer(w,h,true);bright=buffer(Math.max(2,w/4),Math.max(2,h/4),false);temp=buffer(bright.getWidth(),bright.getHeight(),false);}
  fbo.begin();
 }
 void pass(FrameBuffer target,Texture source,ShaderProgram p,float dx,float dy){
  target.begin();batch.setProjectionMatrix(projection.setToOrtho2D(0,0,target.getWidth(),target.getHeight()));batch.setShader(p);batch.begin();
  if(p==blur)p.setUniformf("u_dir",dx,dy);
  batch.draw(source,0,0,target.getWidth(),target.getHeight(),0,0,1,1);batch.end();target.end();
 }
 void end(float speed,float panX,float panY,boolean bloom,boolean daytime,float effect,float smoke,float time,float sunX,float sunY){
  fbo.end();Gdx.gl.glDisable(GL20.GL_DEPTH_TEST);Gdx.gl.glDepthMask(true);batch.disableBlending();
  if(bloom){pass(bright,fbo.getColorBufferTexture(),extract,0,0);pass(temp,bright.getColorBufferTexture(),blur,1.5f/bright.getWidth(),0);pass(bright,temp.getColorBufferTexture(),blur,0,1.5f/bright.getHeight());}
  batch.setProjectionMatrix(projection.setToOrtho2D(0,0,Gdx.graphics.getBackBufferWidth(),Gdx.graphics.getBackBufferHeight()));batch.setShader(combine);batch.begin();
  bright.getColorBufferTexture().bind(1);Gdx.gl.glActiveTexture(GL20.GL_TEXTURE0);
  combine.setUniformi("u_bloom",1);combine.setUniformf("u_glow",bloom?.16f:0);combine.setUniformf("u_day",daytime?1f:0f);combine.setUniformf("u_fx",effect);combine.setUniformf("u_smoke",smoke);combine.setUniformf("u_time",time);combine.setUniformf("u_sun",sunX,sunY);combine.setUniformf("u_speed",speed);combine.setUniformf("u_pan",panX,panY);
  batch.draw(fbo.getColorBufferTexture(),0,0,Gdx.graphics.getBackBufferWidth(),Gdx.graphics.getBackBufferHeight(),0,0,1,1);
  batch.end();batch.enableBlending();
 }
 void dispose(){if(fbo!=null){fbo.dispose();bright.dispose();temp.dispose();}batch.dispose();extract.dispose();blur.dispose();combine.dispose();}
}
