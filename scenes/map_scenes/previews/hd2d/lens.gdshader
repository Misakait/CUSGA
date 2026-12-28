shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float night;
uniform float dusk;
uniform float clock;

void fragment(){
	vec2 uv = SCREEN_UV;
	float outside = smoothstep(.30,.52,abs(uv.y-.50));
	vec3 c=textureLod(screen,uv,0.).rgb;
	vec3 bloom=textureLod(screen,uv,3.).rgb;
	c=mix(c,textureLod(screen,uv,1.9).rgb,outside*.8);
	c+=max(bloom-vec3(.59),0.)*.28;
	float x = uv.x+.28*uv.y+sin(clock*.23)*.018;
	float ray=pow(max(0.,cos(x*39.+.3*sin(clock*.38))),6.)*.4+pow(max(0.,cos(x*17.)),10.);
	c+=vec3(1.,.83,.47)*ray*.098*(1.-night)*pow(1.-uv.y,2.);
	c=mix(c,vec3(.74,.91,.79),(1.-smoothstep(0.,.23,uv.y))*.13*(1.-night));
	c+=vec3(.045,.016,.003)*dusk;
	c*=1.-.40*dot(uv-.5,uv-.5);
	COLOR=vec4(c,1.);
}
