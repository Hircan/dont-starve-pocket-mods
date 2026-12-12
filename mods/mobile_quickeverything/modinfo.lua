name = "Mobile Quick Everything"
description = "항목별 속도를 독립 설정합니다. 모두 기본 1배. 달리기, 바닥 줍기, 식물 채집, 벌목, 채광, 삽질, 망치질, 제작, 요리 동작. 냄비 조리 대기시간은 유지합니다."
author = "Pocket API6 adaptation"
version = "1.0.1"
forumthread = ""
api_version = 6
dont_starve_compatible = true
reign_of_giants_compatible = true
configuration_options = {}
local labels={
 {"run","달리기"},{"pickup","바닥 아이템 줍기"},{"plant","식물 채집"},
 {"chop","벌목"},{"mine","채광"},{"dig","삽질"},{"hammer","망치질"},
 {"build","제작"},{"cook","요리 시작 동작"},
}
local values={.5,1,1.25,1.5,2,3}
local descriptions={"0.5x","1x (기본 / 해제)","1.25x","1.5x","2x","3x"}
for i=1,#labels do
 local entry=labels[i]
 local options={}
 for j=1,#values do
  options[#options+1]={description=descriptions[j],data=values[j]}
 end
 configuration_options[#configuration_options+1]={name=entry[1].."_speed",label=entry[2],options=options,default=1}
end
