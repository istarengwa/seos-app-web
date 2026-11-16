# Selectors are application-owned; values have already passed StudioVersion's allowlists.
class StudioTheme
  def self.css(tokens)
    rules = []
    rules << ".btn,.maquette-surface .btn{border-radius:var(--button-radius)}" if tokens.key?("button-radius")
    rules << ".card,.maquette-surface :is(.exchange-card,.ad-card,.travel-card,.support-card,.testimonial){border-radius:var(--card-radius)}" if tokens.key?("card-radius")
    rules << ".section,.maquette-surface .section{padding-block:var(--section-space)}" if tokens.key?("section-space")
    wave = ".hero::after,.maquette-surface .hero-wave,.section-decoration,.maquette-surface .hero-organic-cut,.maquette-surface .page-hero-organic-cut,.maquette-surface .yoga-separator"
    wave_layers = ".maquette-surface .site-wave-layers"
    rules << "#{wave}{height:var(--wave-height)}" if tokens.key?("wave-height")
    rules << "#{wave},#{wave_layers}{rotate:var(--wave-angle);scale:1.08;transform-origin:center}" if tokens.key?("wave-angle")
    shapes = { "wave" => "58% 42% 0 0 / 70% 90% 0 0", "curve" => "50% 50% 0 0 / 100% 100% 0 0", "diagonal" => "0", "flat" => "0" }
    if tokens.key?("wave-shape")
      rules << ".maquette-surface :is(.hero-organic-cut,.page-hero-organic-cut,.yoga-separator){background:var(--cream)}.maquette-surface :is(.hero-organic-cut,.page-hero-organic-cut,.yoga-separator)>svg{display:none}"
      rules << "#{wave}{border-radius:#{shapes.fetch(tokens['wave-shape'])};clip-path:#{tokens['wave-shape'] == 'diagonal' ? 'polygon(0 100%,100% 0,100% 100%)' : 'none'}}"
    end
    if tokens.key?("wave-roundness") && !tokens["wave-shape"].in?(%w[diagonal flat])
      rules << "#{wave}{border-radius:var(--wave-roundness) calc(100% - var(--wave-roundness)) 0 0 / 100% 100% 0 0;overflow:hidden}"
    end
    if tokens["motion"] != "none" && (tokens.key?("wave-speed") || tokens.key?("wave-amplitude") || tokens["motion"].in?(%w[subtle standard]))
      amplitude = tokens["motion"] == "subtle" ? "8px" : "16px"
      rules << "#{wave},#{wave_layers}{animation:seos-wave var(--wave-speed,8s) ease-in-out infinite alternate}"
      rules << "@keyframes seos-wave{from{translate:0 0}to{translate:0 var(--wave-amplitude,#{amplitude})}}"
    end
    rules << ".maquette-surface.maquette-surface{font-family:var(--font-body)}" if tokens.key?("font-body")
    rules << "h1,h2,h3,h4,h5,h6,.maquette-surface :is(h1,h2,h3,h4,h5,h6){font-family:var(--font-heading)}" if tokens.key?("font-heading")
    rules << "@media(prefers-reduced-motion:reduce){*,*::before,*::after{animation:none!important;transition:none!important;scroll-behavior:auto!important}}"
    rules.join
  end
end
