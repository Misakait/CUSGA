shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float night : hint_range(0, 1);
uniform float clock;
uniform vec2 falls;
uniform float has_falls;
varying vec2 place;

void vertex(){
	place = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7))) * 43758.5453);
}
float noise(vec2 p){
	vec2 i=floor(p);
	vec2 u=fract(p);
	u=u*u*(3.0-2.0*u);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),u.x),mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.,1.)),u.x),u.y);
}
void fragment(){
	vec2 p=floor(place*18.)/18.;
	float tide=noise(p*vec2(.38,.9)+vec2(clock*.075,0.));
	float band=noise(p*vec2(1.15,7.)+vec2(clock*.31,tide*2.+clock*.4));
	float light=floor((tide*.68+band*.32)*6.)/6.;
	vec3 deep=mix(vec3(.034,.23,.29),vec3(.028,.078,.17),night);
	vec3 shallow=mix(vec3(.14,.65,.61),vec3(.046,.28,.39),night);
	vec3 c=mix(deep,shallow,light);
	float sun = exp(-pow(abs(p.x + 5. + sin(p.y*.6)*2.)*.21,2.));
	float ripple=smoothstep(.79,.84,band+.12*sun+.05*sin(clock+p.y));
	c+=vec3(.11,.16,.13)*sun*(1.-.7*night);
	c+=mix(vec3(.96,.86,.51),vec3(.3,.68,.84),night)*ripple*(.23+sun*.7);
	float sx = abs(p.x-falls.x);
	// 用破碎的涟漪淡出落水点，避免出现整块矩形亮面。
	float radius = length(vec2(sx*.72,(p.y-falls.y)*1.35));
	float foam = (1.-smoothstep(.36,1.10,radius+.21*noise(p*6.0)))*step(.53,band+tide*.24);
	c+=vec3(.45,.63,.56)*foam*has_falls*(1.-.45*night);
	ALBEDO=c;
}
