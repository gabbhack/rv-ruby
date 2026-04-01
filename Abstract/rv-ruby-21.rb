require File.expand_path("../Abstract/portable-formula", __dir__)

class RvRuby21 < Formula
  def self.inherited(subclass)
    subclass.class_eval do
      super

      desc "Powerful, clean, object-oriented scripting language"
      homepage "https://www.ruby-lang.org/"
      license "Ruby"

      livecheck do
        formula "ruby"
        regex(/href=.*?ruby[._-]v?(2\.1\.\d+)\.t/i)
      end

      keg_only "portable formulae are keg-only"

      depends_on "pkgconf" => :build
      depends_on "portable-libyaml@0.2.5" => :build
      depends_on "portable-openssl@3.5.1" => :build

      on_linux do
        depends_on "portable-libedit" => :build
        depends_on "portable-libffi@3.5.1" => :build
        depends_on "portable-libxcrypt@4.4.38" => :build
        depends_on "portable-zlib@1.3.1" => :build

        on_intel do
          depends_on "glibc@2.13" => :build
        end
        on_arm do
          depends_on "glibc@2.17" => :build
        end
        depends_on "linux-headers@4.4" => :build
      end

      prepend PortableFormulaMixin
    end
  end

  def install
    dep_names = deps.map(&:name)
    libyaml = Formula[dep_names.find{|d| d.start_with?("portable-libyaml") }]
    openssl = Formula[dep_names.find{|d| d.start_with?("portable-openssl") }]

    args = %W[
      --prefix=#{prefix}
      --enable-load-relative
      --with-out-ext=win32,win32ole
      --without-gmp
      --disable-install-doc
      --disable-install-rdoc
      --disable-dependency-tracking
      --with-libyaml-dir=#{libyaml.opt_prefix}
    ]

    if OS.mac?
      args += %W[--enable-libedit]
    end

    if OS.linux?
      libffi = Formula[dep_names.find{|d| d.start_with?("portable-libffi") }]
      libxcrypt = Formula[dep_names.find{|d| d.start_with?("portable-libxcrypt") }]
      zlib = Formula[dep_names.find{|d| d.start_with?("portable-zlib") }]
      libedit = Formula[dep_names.find{|d| d.start_with?("portable-libedit") }]

      ENV["XCFLAGS"] = "-I#{libxcrypt.opt_include}"
      ENV["XLDFLAGS"] = "-L#{libxcrypt.opt_lib}"

      args += %W[
        --enable-libedit=#{libedit.opt_prefix}
        --with-libffi-dir=#{libffi.opt_prefix}
        --with-zlib-dir=#{zlib.opt_prefix}
      ]

      args << "MKDIR_P=/bin/mkdir -p"
      args << "ac_cv_lib_z_uncompress=no"
    end

    ENV["cflags"] = ENV.delete("CFLAGS")
    ENV["cppflags"] = ENV.delete("CPPFLAGS")
    ENV["cxxflags"] = ENV.delete("CXXFLAGS")

    system "./configure", *args
    system "make"
    system "make", "install"

    abi_version = `#{bin}/ruby -rrbconfig -e 'print RbConfig::CONFIG["ruby_version"]'`
    abi_arch = `#{bin}/ruby -rrbconfig -e 'print RbConfig::CONFIG["arch"]'`

    if OS.linux?
      inreplace lib/"ruby/#{abi_version}/#{abi_arch}/rbconfig.rb" do |s|
        s.gsub! ENV.cxx, "c++"
        s.gsub! ENV.cc, "cc"
        s.sub!(/(CONFIG\[".+"\] = )"gcc-(.*)-\d+"/, '\\1"\\2"') if s.to_s.include?("gcc-")
      end

      cp libxcrypt.lib/"libcrypt.a", lib/"libcrypt.a"
    end

    # Openssl backport stuff if applicable
    libexec.mkpath
    cp openssl.libexec/"etc/openssl/cert.pem", libexec/"cert.pem"
    openssl_rb = lib/"ruby/#{abi_version}/openssl.rb"
    if File.exist?(openssl_rb)
      inreplace openssl_rb, "require 'openssl.so'", <<~EOS.chomp
        ENV["PORTABLE_RUBY_SSL_CERT_FILE"] = ENV["SSL_CERT_FILE"] || File.expand_path("../../libexec/cert.pem", RbConfig.ruby)
        \\0
      EOS
    end
  end

  def test
    cp_r Dir["#{prefix}/*"], testpath
    ENV["PATH"] = "/usr/bin:/bin"
    ruby = (testpath/"bin/ruby").realpath
    assert_equal version.to_s.split("-").first, shell_output("#{ruby} -e 'puts RUBY_VERSION'").chomp
    assert_equal ruby.to_s, shell_output("#{ruby} -e 'puts RbConfig.ruby'").chomp
    assert_equal "3632233996",
      shell_output("#{ruby} -rzlib -e 'puts Zlib.crc32(\"test\")'").chomp
    assert_equal '{"a"=>"b"}',
      shell_output("#{ruby} -ryaml -e 'puts YAML.load(\"a: b\")'").chomp

    system testpath/"bin/gem", "environment"
    super
  end
end
