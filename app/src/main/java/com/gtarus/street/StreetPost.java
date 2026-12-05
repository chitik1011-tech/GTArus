package com.gtarus.street;
import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.*;
import com.badlogic.gdx.graphics.g2d.SpriteBatch;
import com.badlogic.gdx.graphics.glutils.FrameBuffer;
import com.badlogic.gdx.graphics.glutils.ShaderProgram;
import com.badlogic.gdx.math.Matrix4;
final class StreetPost {
 final SpriteBatch batch=new SpriteBatch();
 final ShaderProgram shader;
 FrameBuffer fbo;
 int width,height;
 StreetPost(){
  shader=new ShaderProgram(
   "attribute vec4 a_position; attribute vec4 a_color; attribute vec2 a_texCoord0; uniform mat4 u_projTrans; varying vec2 uv; void main(){uv=a_texCoord0;gl_Position=u_projTrans*a_position;}",
   "#ifdef GL_ES\nprecision mediump float;\n#endif\nvarying vec2 uv; uniform sampler2D u_texture; uniform vec2 u_pan; uniform float u_speed; void main(){vec2 radial=(uv-vec2(.5,.52))*u_speed; vec2 v=radial+u_pan; vec3 c=vec3(0.0); for(int i=0;i<7;i++){float k=float(i)/6.0; c+=texture2D(u_texture,clamp(uv-v*k,0.001,0.999)).rgb;} c/=7.0; c=mix(c,c*c*(3.0-2.0*c),.13); gl_FragColor=vec4(c,1.0);}");
  if(!shader.isCompiled())throw new IllegalStateException(shader.getLog());
  batch.setShader(shader);
 }
 void begin(float scale){
  int w=Math.max(2,(int)(Gdx.graphics.getBackBufferWidth()*scale)),h=Math.max(2,(int)(Gdx.graphics.getBackBufferHeight()*scale));
  if(fbo==null||w!=width||h!=height){if(fbo!=null)fbo.dispose();width=w;height=h;fbo=new FrameBuffer(Pixmap.Format.RGBA8888,w,h,true);fbo.getColorBufferTexture().setFilter(Texture.TextureFilter.Linear,Texture.TextureFilter.Linear);}
  fbo.begin();
 }
 void end(float speed,float panX,float panY){
  fbo.end();Gdx.gl.glDisable(GL20.GL_DEPTH_TEST);Gdx.gl.glDepthMask(true);
  batch.setProjectionMatrix(new Matrix4().setToOrtho2D(0,0,Gdx.graphics.getBackBufferWidth(),Gdx.graphics.getBackBufferHeight()));
  batch.disableBlending();batch.begin();shader.setUniformf("u_speed",speed);shader.setUniformf("u_pan",panX,panY);
  batch.draw(fbo.getColorBufferTexture(),0,0,Gdx.graphics.getBackBufferWidth(),Gdx.graphics.getBackBufferHeight(),0,0,1,1);
  batch.end();batch.enableBlending();
 }
 void dispose(){if(fbo!=null)fbo.dispose();batch.dispose();shader.dispose();}
}
