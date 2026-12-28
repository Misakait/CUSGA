shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float clock;
uniform float night;
void fragment(){
	vec2 p = floor(UV*vec2(32.,38.));
	float spray = sin(p.x*29.3+floor(clock*7.))*0.5+0.5;
	float wave = fract(p.y/38.-clock*1.7+sin(floor(p.x/3.)*15.8));
	float v = step(0.42,wave)*0.25+step(0.86,wave)*0.38;
	v+=step(31.-spray*6.,p.y)*.72+step(p.y,1.)*.31;
	ALBEDO=mix(vec3(.10,.50,.57),vec3(.82,1.,.98),min(v,1.))*mix(vec3(1.),vec3(.43,.67,.91),night);
}