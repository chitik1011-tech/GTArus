package com.gtarus.street;
import org.junit.Test;
import static org.junit.Assert.*;
public class ArcadeTest {
 @Test public void accelerationDoesNotOvershoot(){assertEquals(5,Arcade.approach(4,5,3),0.001f);assertEquals(2,Arcade.approach(5,2,9),0.001f);}
 @Test public void buildingsAreSolid(){assertTrue(Arcade.intersects(5.2f,0,0.5f,0,0,10,10));assertFalse(Arcade.intersects(6,0,0.5f,0,0,10,10));}
 @Test public void trickReturnsToLevel(){assertEquals(0,Arcade.trickAngle(0),0.001f);assertEquals(38,Arcade.trickAngle(.5f),0.001f);assertEquals(0,Arcade.trickAngle(1),0.001f);}
}
