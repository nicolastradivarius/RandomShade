/*
	VHS Pro by Vladmir Storm
	
	Ported by Marty McFly and Matsilagi

	Updated for ReShade 4+ by Marot Satil and Bapho


	************************************************

	by Stradivarius:
	
	This piece of code was extracted (and slightly edited) from the VHSPro shader,
	which was ported and edited by the people mentioned at the beginning.

	My goal was to create a simplified shader containing only the bleeding effect with the Old Three-Phase filter,
	by removing all the passes and code associated with the other VHSPro features.
	I frequently used this VHSPro shader a lot just to set this filter and disable all the other features,
	so I decided to remove them and keep it simple with only what I want.
	
	This results in just a filter (and more performant than the whole VHSPro shader,
	since disabling all the other features does not avoid them from being computed).
*/

#include "ReShade.fxh"

uniform float bleedAmount <
	ui_type = "slider";
	ui_min = 0.0;
	ui_max = 15.0;
	ui_label = "Bleed Stretch [VHSPro]";
	ui_tooltip = "Length of the bleeding.";
> = 1.0;

#define _ScreenParams float2(BUFFER_WIDTH, BUFFER_HEIGHT)
#define vhsPixelSize float2(BUFFER_RCP_WIDTH, BUFFER_RCP_HEIGHT)
uniform float Timer < source = "timer"; >;

sampler2D SamplerColorVHS {
	Texture = ReShade::BackBufferTex;
	AddressU = Clamp;
	AddressV = Clamp;
};

float3 rgb2yiq(float3 c) {   
	return float3 (
		0.2989*c.x + 0.5959*c.y + 0.2115*c.z,
		0.5870*c.x - 0.2744*c.y - 0.5229*c.z,
		0.1140*c.x - 0.3216*c.y + 0.3114*c.z
	);
};

float3 yiq2rgb(float3 c) {				
	return float3 (
		1.0*c.x + 1.0*c.y +1.0*c.z,
		0.956*c.x - 0.2720*c.y - 1.1060*c.z,
		0.6210*c.x - 0.6474*c.y + 1.7046*c.z
	);
};

float3 t2d(float2 p) {
	return rgb2yiq (
		tex2Dlod (
			SamplerColorVHS, float4( p, 0.0, 0.0 ) 
		).rgb
	);
}

#define fixCoord (p - float2( 0.5 * vhsPixelSize.x, .0)) 
#define fetch_offset(offset, one_x) t2d(fixCoord + float2( (offset) * (ONE_X), 0.0));



float4 OldThreePhase(float4 pos: SV_Position, float2 txcoord: TEXCOORD): SV_Target {
	const float t = Timer.x * 0.001;
	float2 p = txcoord.xy;

	float ONE_X = (1.0) / (_ScreenParams.x);  // 1px
    ONE_X *= bleedAmount; // longer tails, more bleeding, default 1.

	int bleedLength = 21;
	
	//Old Three-Phase
	float luma_filter[33] = {
		-0.000071070,
		-0.000032816,
		 0.000128784,
		 0.000134711,
		-0.000226705,
		-0.000777988,
		-0.000997809,
		-0.000522802,
		 0.000344691,
		 0.000768930,
		 0.000275591,
		-0.000373434,
		 0.000522796,
		 0.003813817,
		 0.007502825,
		 0.006786001,
		-0.002636726,
		-0.019461182,
		-0.033792479,
		-0.029921972,
		 0.005032552,
		 0.071226466,
		 0.151755921,
		 0.218166470,
		 0.243902439,
		 0.000000000,
		 0.000000000,
		 0.000000000,
		 0.000000000,
		 0.000000000,
		 0.000000000,
		 0.000000000,
		 0.000000000
	};

	float chroma_filter[33] = {
		0.001845562,
		0.002381606,
		0.003040177,
		0.003838976,
		0.004795341,
		0.005925312,
		0.007242534,
		0.008757043,
		0.010473987,
		0.012392365,
		0.014503872,
		0.016791957,
		0.019231195,
		0.021787070,
		0.024416251,
		0.027067414,
		0.029682613,
		0.032199202,
		0.034552198,
		0.036677005,
		0.038512317,
		0.040003044,
		0.041103048,
		0.041777517,
		0.042004791,
		0.000000000,
		0.000000000,
		0.000000000,
		0.000000000,
		0.000000000,
		0.000000000,
		0.000000000,
		0.000000000
	};

	//Bleeding
	float3 signal = float3(0.0,0.0,0.0);
	float3 norm = float3(0.0,0.0,0.0);
	float3 adj = float3(0.0,0.0,0.0);
	
	const int taps = bleedLength - 4;

	for (int ii = 0; float(ii) < float(taps) % 1023; ii++) {
		const float offset = float(ii);
		const float3 sums = fetch_offset(offset - float(taps), ONE_X) + fetch_offset(float(taps) - offset, ONE_X) ;

		adj = float3(luma_filter[ii+3], chroma_filter[ii], chroma_filter[ii]);
		signal += sums * adj;
		norm += adj;
	}

	adj = float3(luma_filter[taps], chroma_filter[taps], chroma_filter[taps]);

	signal += t2d(fixCoord) * adj;
	norm += adj;
	signal = signal / norm;

	float3 rgb = yiq2rgb(signal);

	return float4(rgb, 1.0);
}

technique Old_Three_Phase {
	pass Old_Three_Phase {
		VertexShader = PostProcessVS;
		PixelShader = OldThreePhase;
	}
}