# yt-dlp shell functions — DJ-ready audio downloader
# Source from ~/.zshrc:  source ~/yt-dlp-scripts/yt-dlp.zsh
#
# The functions live in yt-dlp.sh (one copy of the code for sh, bash and zsh).
# They are loaded with sticky sh emulation, so they behave the same whatever
# options your .zshrc sets. This file adds zsh tab completion on top.
# Functions, environment variables and docs: see yt-dlp.sh and README.md.

emulate sh -c '. "$1"' _ "${${(%):-%x}:A:h}/yt-dlp.sh"

if [[ -n "$ZSH_VERSION" ]] && (( $+functions[compdef] )); then
  _dlsong_comp()     { _arguments '1:URL:' '2:Output dir:_files -/' }
  _dlflac_comp()     { _arguments '1:URL:' '2:Output dir:_files -/' }
  _dlvideo_comp()    { _arguments '1:URL:' '2:Output dir:_files -/' }
  _dlplaylist_comp() { _arguments '1:URL:' '2:Output dir:_files -/' }
  _dlalbum_comp()    { _arguments '1:URL:' '2:Album name:' '3:Output dir:_files -/' }
  _dlchannel_comp()  { _arguments '1:URL:' '2:Output dir:_files -/' }
  _dlsearch_comp()   { _arguments '1:Search query:' '2:Output dir:_files -/' }
  _dlmix_comp()      { _arguments '1:URL:' '2:Output dir:_files -/' }
  compdef _dlsong_comp     dlsong
  compdef _dlflac_comp     dlflac
  compdef _dlvideo_comp    dlvideo
  compdef _dlplaylist_comp dlplaylist
  compdef _dlalbum_comp    dlalbum
  compdef _dlchannel_comp  dlchannel
  compdef _dlsearch_comp   dlsearch
  compdef _dlmix_comp      dlmix
fi
