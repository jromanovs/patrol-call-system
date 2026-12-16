xml.instruct!
xml.urlset(xmlns: "http://www.sitemaps.org/schemas/sitemap/0.9", "xmlns:xhtml": "http://www.w3.org/1999/xhtml") do
  # #317: every address of the sign-in page names all of them, itself too.
  sign_in_addresses.each_value do |address|
    xml.url do
      xml.loc address
      sign_in_addresses.each { |language, alternate| xml.xhtml :link, rel: "alternate", hreflang: language, href: alternate }
    end
  end
end
