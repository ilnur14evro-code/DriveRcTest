#!/data/data/com.termux/files/usr/bin/bash
# Drive RC / Sunset Pass. Bash 5+, fixed 40 ms simulation steps.
export LC_ALL=C
finish=270000
record=${HOME:-.}/.drive-rc-best
best=0
if [[ -f $record ]] && read -r value < "$record" && [[ $value =~ ^[1-9][0-9]{0,7}$ ]]; then
    best=$value
fi

reset_race() {
    skid=0 state=ready tick=0 dist=0 speed=0 lane=0 x=0 boost=0 fuel=100
    brake=0 hit=0 place=6 bend=0 warning=0 newbest=0
    pos=(900 2200 3600 5100 6800)
    track=(-1 1 0 -1 1)
    pace=(119 130 141 153 164)
    colors=(45 39 226 208 201)
    # Signed curvature for each 150 m sector.
    turns=(0 0 1 1 0 -2 0 -1 0 2 0 1 -1 0 -2 0 2 0 -1 0 0 0)
}

key() {
    case $1 in
        q|Q) exit 0 ;;
        r|R) reset_race; return ;;
        p|P) case $state in race) state=pause;; pause) state=race;; esac; return ;;
    esac
    if [[ $state == ready || $state == done ]]; then
        case $1 in up|w|W|' '|'' ) reset_race; state=race;; esac
        return
    fi
    [[ $state == race ]] || return
    case $1 in
        left|a|A) ((lane > -1)) && ((lane--)) ;;
        right|d|D) ((lane < 1)) && ((lane++)) ;;
        down|s|S) brake=10; boost=0 ;;
        up|w|W|' ') if ((fuel >= 25 && boost == 0)); then
            ((fuel-=25)); boost=40; brake=0
        fi ;;
    esac
}

step() {
    local i gap dx target limit=185 sector
    ((tick++, sector=dist/13500, bend=turns[sector], warning=0))
    if ((dist%13500 > 8100)); then warning=${turns[sector+1]}; fi
    ((target=lane*100))
    if ((x < target)); then ((x+=20)); elif ((x > target)); then ((x-=20)); fi
    if ((hit)); then ((hit--)); fi
    if ((brake)); then
        ((brake--, speed-=7, speed=speed<0?0:speed))
    elif ((boost)); then
        ((boost--, speed+=6, speed=speed>245?245:speed))
    else
        if ((speed<limit)); then ((speed+=speed<100?3:1))
        elif ((speed>limit)); then ((speed-=2)); fi
        if ((tick%6==0 && fuel<100)); then ((fuel++)); fi
    fi
    # The inside lane lets you carry more speed through a hairpin.
    skid=0
    if ((bend*bend==4 && x*bend<100 && speed>155)); then
        ((speed-=5, skid=1, boost=0))
    fi
    ((dist+=speed))
    place=1
    for i in "${!pos[@]}"; do
        ((pos[i]+=pace[i], gap=pos[i]-dist, dx=x-track[i]*100))
        if ((gap>=0 && gap<360 && dx>-52 && dx<52 && speed>pace[i] && !hit)); then
            ((speed=pace[i]-55, hit=25, boost=0))
        fi
        ((gap>0)) && ((place++))
    done
    if ((dist>=finish)); then
        state=done
        if ((best==0 || tick<best)); then
            best=$tick newbest=1
            printf '%s\n' "$best" > "$record" || newbest=0
        fi
    fi
}

size_screen() {
    read -r rows cols < <(stty size)
    ((w=cols-1, w=w>99?99:w, h=rows>34?34:rows, mid=w/2, depth=h-8))
    printf -v spaces '%*s' 120 ''
    dots=${spaces// /.}
    dirty=0
    printf '\e[2J'
}

# Each road scanline stores its projected centre and lane spacing.
road() {
    local y c l z half left right dash edge grass stripe curve
    curve=${turns[(dist+2700)/13500]}
    for ((y=0;y<=depth;y++)); do
        ((z=depth-y, c=mid+curve*w*z*z/(10*depth*depth),
          l=2+(w-10)*y/(3*depth), half=3*l/2, left=c-half-1, right=w-left-3*l-2))
        center[y]=$c spacing[y]=$l
        ((stripe=(dist/90+180*depth/(y+2))/7%2))
        dash=' '; edge='#'; grass=28
        if ((stripe)); then dash='|'; edge='+'; grass=22; fi
        if ((dist<finish && (finish-dist)/90 < 110 && y==depth*16/(16+(finish-dist)/90))); then
            dash='#'; edge='#'
        fi
        local pad=${spaces:0:l-1}
        [[ $dash == '#' ]] && pad=${pad// /#}
        frame+="\e[48;5;${grass}m\e[32m${dots:0:left}\e[97;41m$edge\e[48;5;237m$pad$dash$pad$dash$pad \e[41m$edge\e[48;5;${grass}m\e[32m${dots:0:right}\e[0m\r\n"
    done
}

car() {
    local y=$1 offset=$2 color=$3 cx row
    ((cx=center[y]+offset*spacing[y]/100+1, row=6+y))
    frame+="\e[48;5;237;38;5;${color}m"
    if ((spacing[y]>=7 && y>=2)); then
        frame+="\e[$((row-2));$((cx-2))H ___ \e[$((row-1));$((cx-3))H /===\0134 \e[$row;$((cx-3))H[O###O]"
    elif ((spacing[y]>=5 && y>=1)); then
        frame+="\e[$((row-1));$((cx-1))H/_\0134\e[$row;$((cx-2))H[o=o]"
    else
        frame+="\e[$row;$((cx-1))H[=]"
    fi
    frame+='\e[0m'
}

banner() {
    local line=$1 label=$2
    frame+="\e[$line;$((1+(w-${#label})/2))H\e[1;30;103m$label\e[0m"
}

draw() {
    local frame='' hud msg i y gap col time besttime hills sun
    if ((w<31 || h<14)); then printf '\e[HNeed 32x14'; return; fi
    printf -v time '%d.%02d' "$((tick/25))" "$((tick%25*4))"
    printf -v besttime '%d.%02d' "$((best/25))" "$((best%25*4))"
    printf -v hud ' %3d km/h  %d/6  %4dm  N%3d' "$speed" "$place" "$((dist>=finish?3000:dist/90))" "$fuel"
    frame="\e[H\e[1;97;40m$hud${spaces:0:w-${#hud}}\e[0m\r\n"
    msg=" $time s   BEST $besttime"
    if ((warning)); then
        if ((warning>0)); then msg=' >>> RIGHT'; else msg=' <<< LEFT'; fi
        ((warning*warning==4)) && msg+='  TIGHT!'
    fi
    ((boost)) && msg=' >>> NITRO >>>'
    ((skid)) && msg=' SKID!  TAKE INSIDE LANE'
    ((hit)) && msg=' CRASH!'
    frame+="\e[30;46m$msg${spaces:0:w-${#msg}}\e[0m\r\n"
    sun=$((mid+6-bend*2))
    hills='  /\    _/\    /\_     /\    /\    _/\    /\_     /\    /\    _/\    /\_     /\    /\    _/\    /\_     /\    /\'
    hills=${hills:4+bend*2:w}
    hills=${hills//\\/\\0134}
    frame+="\e[48;5;54;93m${spaces:0:sun}___${spaces:0:w-sun-3}\r\n\e[48;5;168m${spaces:0:sun-1}(###)${spaces:0:w-sun-4}\r\n\e[48;5;215;30m$hills\e[0m\r\n"
    road
    frame+="\e[37;40m A/D steer  W N2O  S brake${spaces:0:w-26}\r\n P pause   R reset   Q quit${spaces:0:w-27}\e[0m"
    for ((i=4;i>=0;i--)); do
        ((gap=pos[i]-dist))
        if ((gap>=0 && gap<9900)); then
            ((y=depth*1440/(1440+gap)))
            car "$y" "$((track[i]*100))" "${colors[i]}"
        fi
    done
    col=51
    ((hit%4>=2)) && col=196
    car "$depth" "$x" "$col"
    case $state in
        ready) banner 5 ' DRIVE RC / SUNSET PASS '; banner 7 ' 3 KM  |  UP TO START ' ;;
        pause) banner 6 ' PAUSED / P TO RESUME ' ;;
        done) banner 5 " FINISH #$place  ${time}s "
            if ((newbest)); then banner 7 ' NEW BEST!  UP TO RETRY '; else banner 7 ' UP TO RETRY '; fi ;;
    esac
    printf '%b' "$frame"
}

self_test() {
    reset_race
    key up; key right
    for ((j=0;j<5;j++)); do step; done
    ((x==100 && speed==15)) || return 1
    key up; step
    ((fuel==75 && boost==39)) || return 1
    key down; step
    ((brake==9 && !boost)) || return 1
    reset_race; key up
    speed=180; pos[2]=250
    step
    ((hit && speed<100)) || return 1
    record=/dev/null best=0
    while [[ $state == race ]] && ((tick<5000)); do step; done
    [[ $state == done ]] && ((best==tick && place>=1 && place<=6)) || return 1
    printf 'OK  3000 m in %d ticks, rank %d/6\n' "$tick" "$place"
}

if [[ $1 == --test ]]; then self_test; exit $?; fi
if [[ ! -t 0 || ! -t 1 ]]; then echo 'Run in a terminal with bash drive.sh'; exit 1; fi
saved=$(stty -g) || exit 1
cleanup() {
    stty "$saved"
    printf '\e[0m\e[?25h\e[?1049l'
}
trap cleanup EXIT
trap 'exit 0' INT TERM HUP
trap 'dirty=1' WINCH
stty -echo -icanon min 1 time 0
printf '\e[?1049h\e[?25l'
reset_race
dirty=1
next=0
while :; do
    if ((dirty)); then size_screen; fi
    now=${EPOCHREALTIME/./}
    if ((next-now>200000)); then next=$now; fi
    if ((now>=next)); then
        if ((now-next>200000)); then next=$now; fi
        while ((now>=next)); do
            if [[ $state == race ]] && ((w>=31 && h>=14)); then step; fi
            ((next+=40000))
        done
        draw
    fi
    now=${EPOCHREALTIME/./}
    ((delay=next-now))
    ((delay>0)) || continue
    printf -v timeout '0.%06d' "$delay"
    if IFS= read -rsn1 -t "$timeout" ch; then
        if [[ $ch == $'\e' ]]; then
            IFS= read -rsn2 -t 0.03 seq
            case $seq in
                '[A'|OA) ch=up;; '[B'|OB) ch=down;;
                '[C'|OC) ch=right;; '[D'|OD) ch=left;;
            esac
        fi
        key "$ch"
    fi
done
