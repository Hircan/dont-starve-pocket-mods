name = "Pocket Fixes"
description = "Small fixes for Pocket 1.19.22: chests/iceboxes can be placed at their recipe spacing, beefalo accept twigs in RoG worlds, and the pause menu gets a Save now button (optional autosave on pause). Each fix can be switched off."
author = "Pocket API6 fixes"
version = "1.0.0"
forumthread = ""
api_version = 6
dont_starve_compatible = true
reign_of_giants_compatible = true
configuration_options = {
 {name="language",label="Language / 언어",options={{description="한국어",data="KO"},{description="English",data="EN"}},default="KO"},
 {name="chest_spacing",label="Chest spacing / 상자 간격",options={{description="Compact / 촘촘히",data="compact"},{description="Game default / 기본",data="native"}},default="compact"},
 {name="beefalo_twigs",label="Beefalo eat twigs / 비팔로 잔가지",options={{description="On / 켜기",data=true},{description="Off / 끄기",data=false}},default=true},
 {name="pause_save_button",label="Pause Save button / 저장 버튼",options={{description="On / 켜기",data=true},{description="Off / 끄기",data=false}},default=true},
 {name="pause_autosave",label="Save on pause / 일시정지 저장",options={{description="Off / 끄기",data=false},{description="On / 켜기",data=true}},default=false},
}
