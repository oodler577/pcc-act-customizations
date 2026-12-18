use strict;
use warnings;
use utf8;
use Test::More;
use FindBin;
use Template;
use lib "$FindBin::Bin/../scripts/lib";
use Pcc::Deploy qw(read_text);

my $r = "$FindBin::Bin/..";
my $reference = $ENV{ACT_REFERENCE_LIB} || '/opt/pcc-browser/act-reference/lib';
$reference =~ s{/lib/?$}{};
my $tt = Template->new({
    INCLUDE_PATH => [
        "$r/theme/actdocs/templates",
        "$reference/conferences/demo/actdocs/templates",
        "$reference/templates",
    ],
    ENCODING => 'UTF-8',
});

my @flags = qw(is_admin is_talks_admin is_news_admin is_users_admin is_treasurer);
my %tools = (
    is_admin       => ['Access', ['rights']],
    is_talks_admin => ['Program', [qw(talks schedule tracks ical_import export_talks events newevent)]],
    is_news_admin  => ['News', ['newsadmin']],
    is_users_admin => ['Attendees', [qw(export confirm_attend create)]],
    is_treasurer   => ['Payments', [qw(payments csv/payments csv/payment_items)]],
);
my %global_flags = map { $_ => 1 } qw(is_admin is_news_admin);

sub render {
    my ($id, $user, %config) = @_;
    my $html;
    $tt->process('menu', {
        global => {
            conference => { name => 'Test conference' },
            config     => { talks_show_schedule => 0, closed => 0, %config },
            request    => { conference => $id, user => $user },
        },
        make_uri      => sub { "/$id/$_[0]" },
        make_uri_info => sub { "/$id/" . join('/', @_) },
    }, \$html) or die $tt->error;
    return $html;
}

my @contexts = qw(conference winter2026 summer2027);
for my $id (@contexts) {
    my $umbrella = $id eq 'conference';
    for my $role ('guest', 'member', @flags, 'all') {
        my $user = $role eq 'guest' ? undef : {
            has_registered => 1, participation => 1, login => 'test', user_id => 1,
            map { $_ => ($role eq $_ || $role eq 'all') } @flags,
        };
        my $html = render($id, $user);
        my ($admin) = $html =~ m{(<details class="admin-panel">.*?</details>)}s;
        my $public = $html;
        $public =~ s{<details class="admin-panel">.*?</details>}{}s;

        like($public, qr{href="/conference/news"}, "$id $role: shared public news");
        like($public, qr{href="/conference/past-conferences.html">Past Conferences}, "$id $role: archive navigation");
        like($public, qr{href="/winter2026/">Winter 2026 conference}, "$id $role: direct archived ACT link");
        like($public, qr{href="https://perlcommunity.org/conference/winter2026.html">Winter 2026 schedule}, "$id $role: archived schedule");
        unlike($public, qr{href="/(?:summer2026|winter2025|summer2025|winter2024)/"}, "$id $role: no nonexistent ACT archives");
        like($public, qr{href="/conference/speaker-faq.html">Speaker FAQ}, "$id $role: shared public speaker FAQ");
        unless ($umbrella) {
            unlike($html, qr{href="/\Q$id\E/news(?:admin)?"}, "$id $role: no separate edition news links");
        }
        like($public, qr/Current Conference/, "$id $role: current conference heading");
        like($public, qr{href="https://conference.perlcommunity.org/summer2027/">Summer 2027</a>}, "$id $role: current edition link");
        like($public, qr{href="https://conference.perlcommunity.org/summer2027/speak.html">Thinking of speaking}, "$id $role: current speaker guide");
        like($public, qr{href="/newtalk">Submit a talk for the current conference}, "$id $role: stable proposal entry point");
        unlike($html, qr{href="/\Q$id\E/newtalk"}, "$id $role: no edition-relative proposal entry point");

        like($public, qr{href="/\Q$id\E/main"}, "$id $role: login or profile link");
        if ($user) {
            like($public, qr{href="/\Q$id\E/user/1"}, "$id $role: account link");
            like($public, qr{href="/\Q$id\E/logout"}, "$id $role: logout link");
        }
        for my $path (qw(talks favtalks search stats)) {
            my $link = qr{href="/\Q$id\E/\Q$path\E"};
            if ($umbrella) {
                unlike($public, $link, "$id $role: no $path listing");
            } else {
                like($public, $link, "$id $role: public $path listing");
            }
        }

        my $has_tools = grep { (!$umbrella || $global_flags{$_}) && $user && $user->{$_} } @flags;
        is(defined($admin), !!$has_tools, "$id $role: Admin appears only when tools are available");
        unlike($html, qr/<details class="admin-panel"[^>]*open/, "$id $role: tools start collapsed");
        if (defined $admin) {
            my $context = $umbrella ? 'General PCC site' : 'Test conference';
            like($admin, qr{class="admin-context">\Q$context\E</p>}, "$id $role: Admin identifies its context");
        }
        for my $flag (@flags) {
            my ($heading, $paths) = @{ $tools{$flag} };
            my $tool_visible = (!$umbrella || $global_flags{$flag}) && $user && $user->{$flag};
            my $target = $flag eq 'is_news_admin' ? 'conference' : $id;
            my $check = $tool_visible ? \&like : \&unlike;
            $check->($admin // '', qr{<h3>\Q$heading\E</h3>}, "$id $role: $heading visibility");
            for my $path (@$paths) {
                my $link = qr{href="/\Q$target\E/\Q$path\E"};
                $check->($admin // '', $link, "$id $role: $path tool visibility");
                next if $path eq 'talks' && !$umbrella;
                unlike($public, $link, "$id $role: no $path tool among public links");
            }
        }
    }

    my $unregistered = { login => 'test', user_id => 1 };
    my $registered = { %$unregistered, has_registered => 1, participation => 1 };
    my $guest = render($id, undef);
    my $guest_closed = render($id, undef, closed => 1);
    my $member = render($id, $unregistered);
    my $member_closed = render($id, $unregistered, closed => 1);
    my $published = render($id, $registered, talks_show_schedule => 1);
    my $edition_reg = qr{href="/\Q$id\E/register"};
    if ($umbrella) {
        like($guest, qr{href="/register">\{\{New user\}\}}, 'umbrella signup uses the current edition alias');
        like($guest_closed, qr{href="/register"}, 'umbrella settings do not hide current edition signup');
        for my $html ($guest, $guest_closed, $member, $member_closed, $published) {
            unlike($html, $edition_reg, 'umbrella never links to local registration');
        }
        unlike($member, qr{href="/register"}, 'umbrella keeps signed-in users on their account navigation');
    } else {
        like($guest, $edition_reg, "$id: guest can register");
        unlike($guest_closed, $edition_reg, "$id: closed edition hides guest registration");
        like($member, $edition_reg, "$id: existing account can join");
        unlike($member_closed, $edition_reg, "$id: closed edition hides member registration");
        unlike($published, $edition_reg, "$id: registered member does not get a join link");
    }

    my $schedule_check = $umbrella ? \&unlike : \&like;
    for my $path ('schedule', 'timetable.ics', 'myschedule') {
        $schedule_check->($published, qr{href="/\Q$id\E/\Q$path\E"}, "$id: $path visibility when schedule is published");
    }
}
sub render_account_page {
    my ($id, $page, $user) = @_;
    my @local_paths = $id eq 'conference' ? ("$r/editions/conference") : ();
    my $account_tt = Template->new({
        INCLUDE_PATH => [@local_paths, "$r/theme/actdocs/templates", "$reference/templates"],
        ENCODING => 'UTF-8',
    });
    my $layout = '[% BLOCK ui %][% content %][% END %][% INCLUDE $page %]';
    my $html;
    $account_tt->process(\$layout, {
        page       => $page,
        global     => {
            conference => { name => 'Test conference' },
            config     => {
                payment_type => 'TEST', payment_open => 1, payment_invoices => 1,
                talks_submissions_open => 1,
            },
            request    => { conference => $id, user => $user },
        },
        make_uri      => sub { "/$id/$_[0]" },
        make_uri_info => sub { "/$id/" . join('/', @_) },
        loc           => sub {
            my ($text, $url) = @_;
            return qq{<a href="$url">$text</a>} if $text eq 'Download your invoice';
            return $text;
        },
        date_format   => sub { '2026-12-03' },
        talk_link     => sub { 'Test talk' },
        order         => { order_id => 42 },
        orders        => [{ order_id => 42 }],
        talks         => [{ title => 'Test talk' }],
        can_unregister => $user && $user->{has_registered} && !$user->{has_paid},
    }, \$html) or die $account_tt->error;
    return $html;
}

for my $id (@contexts) {
    my $login = render_account_page($id, 'login');
    my $unregistered = render_account_page($id, 'user/main', { user_id => 1 });
    my $registered = render_account_page($id, 'user/main', {
        user_id => 1, has_registered => 1, has_paid => 1,
    });
    my $unpaid = render_account_page($id, 'user/main', { user_id => 1, has_registered => 1 });
    my $edition_registration = qr{href="/\Q$id\E/register"};
    if ($id eq 'conference') {
        like($login, qr{href="/register"}, 'umbrella login signup uses the current edition alias');
        unlike($login, $edition_registration, 'umbrella login has no local signup link');
        unlike($unregistered, $edition_registration, 'umbrella account has no local join link');
        unlike($registered, qr{href="/conference/(?:invoice/42|orders|newtalk)"}, 'umbrella account hides conference participation actions');
        unlike($unpaid, qr{href="/conference/(?:purchase|unregister)"}, 'umbrella account hides purchase and withdrawal links');
        unlike($registered, qr{Test talk}, 'umbrella account hides conference talk listings');
    } else {
        like($login, $edition_registration, "$id login keeps edition signup");
        like($unregistered, $edition_registration, "$id account keeps edition signup");
        like($registered, qr{href="/\Q$id\E/invoice/42"}, "$id account keeps its invoices");
        like($registered, qr{href="/\Q$id\E/orders"}, "$id account keeps order history");
        like($registered, qr{href="/newtalk">Submit a talk for the current conference}, "$id account links to the current proposal form");
        unlike($registered, qr{href="/\Q$id\E/newtalk"}, "$id account has no edition-relative new proposal link");
        like($unpaid, qr{href="/\Q$id\E/purchase"}, "$id account keeps ticket purchase for unpaid attendees");
        like($unpaid, qr{href="/\Q$id\E/unregister"}, "$id account keeps withdrawal when permitted");
        like($registered, qr{Test talk}, "$id account keeps its talk listings");
    }

    for my $path (qw(change photo changepwd logout)) {
        like($registered, qr{href="/\Q$id\E/\Q$path\E"}, "$id account keeps $path");
    }
}

my $archive_tt=Template->new({
 INCLUDE_PATH => ["$r/theme/actdocs/templates", "$r/editions/conference",
                  "$reference/conferences/demo/actdocs/templates", "$reference/templates"],
 ENCODING => 'UTF-8',
});
my $archive;
$archive_tt->process('past-conferences.html',{
 global=>{request=>{conference=>'conference',language=>'en'},config=>{general_full_uri=>'https://conference.perlcommunity.org/'}},
 loc=>sub{$_[0]},make_uri=>sub{"/conference/$_[0]"},make_uri_info=>sub{"/conference/".join('/',@_)}
},\$archive) or die $archive_tt->error;
like($archive, qr{rel="canonical" href="https://conference.perlcommunity.org/conference/past-conferences.html"}, 'canonical archive page');
my ($archive_body)=$archive=~m{(<main id="content".*?</main>)}s;
ok($archive_body,'archive content rendered');
like($archive_body,qr{href="/winter2026/">Archived conference site},'archive directory has Winter ACT home');
for my $edition (qw(winter2026 summer2026 winter2025 summer2025 winter2024)){
 like($archive_body,qr{href="https://perlcommunity.org/conference/\Q$edition\E.html"}, "archive directory links $edition schedule");
}
unlike($archive_body,qr{href="/(?:summer2026|winter2025|summer2025|winter2024)/"}, 'archive directory has no nonexistent ACT home');
my $ui=read_text("$r/theme/actdocs/templates/ui");
like($ui,qr{class="brand" href="https://conference.perlcommunity.org/"},'brand always links to permanent main home');
like($ui,qr{class="nav-home" href="\[% pcc_home_uri \| html %\]"},'sidebar home retains edition context');
my $home=read_text("$r/theme/actdocs/static/index.html");
unlike($home,qr/aria-label="Current conference edition"/,'old detached announcement strip removed');
like($home,qr{<section class="hero">.*?class="hero-current-edition"}s,'current edition integrated into hero');
like($home,qr{href="https://conference.perlcommunity.org/summer2027/">Summer 2027 details &amp; registration},'main call to action leads to current edition');
like($home, qr{https://perlcommunity.org/conference/winter2026.html}, 'main page thanks Winter speakers and links to the schedule');
like($home, qr{href="/winter2026/">Winter 2026 conference archive}, 'main page links directly to the Winter ACT archive');
like($home, qr{href="/conference/past-conferences.html">All past conferences}, 'main page links to all past conferences');
my $winter=read_text("$r/editions/winter2026/index.html");
like($winter,qr{Thank you to our speakers},'winter archive thanks speakers');
my ($thanks)=$winter=~m{<p class="winter-speaker-thanks">(.*?)</p>}s;
ok(defined($thanks),'winter archive names the speakers');
for my $speaker ('Jay Battikha','George Baugh','Will Braswell','Herbert Breunung','Maruf Çetin','Dr. David Condon','David Duncan','Brett Estrade','Saiful Islam','Justin Kelly','John Napiorkowski','Dr. Adam Russell','Randal L. Schwartz','Chris Stackpole','Dr. Wim Vanderbauwhede','Vincent Zhou'){
    like($thanks,qr/\Q$speaker\E/,"winter archive thanks $speaker");
}
# Only verified PAUSE IDs are displayed, each linked to its author profile.
my %verified_pause = (
    'Jay Battikha' => [qw(DSCULPT)],
    'George Baugh' => [qw(TEODESIAN)],
    'Will Braswell' => [qw(WBRASWELL)],
    'Herbert Breunung' => [qw(LICHTKIND)],
    'Maruf Çetin' => [qw(MCETIN)],
    'Dr. David Condon' => [qw(DCON)],
    'Brett Estrade' => [qw(OODLER)],
    'John Napiorkowski' => [qw(JJNAPIORK)],
    'Dr. Adam Russell' => [qw(ACRUSSELL)],
    'Randal L. Schwartz' => [qw(MERLYN)],
    'Dr. Wim Vanderbauwhede' => [qw(ANDARA WVDB)],
);
for my $speaker (sort keys %verified_pause) {
    my $links = join ' / ', map { qq{<a href="https://metacpan.org/author/$_">$_</a>} } @{$verified_pause{$speaker}};
    like($thanks, qr/\Q$speaker ($links)\E/, "winter archive links verified PAUSE IDs for $speaker");
}
my @author_links = $thanks =~ m{href="https://metacpan.org/author/([A-Z0-9]+)"}g;
is(scalar(@author_links), 12, 'winter archive links exactly the twelve verified author IDs');
for my $speaker ('David Duncan','Saiful Islam','Justin Kelly','Chris Stackpole','Vincent Zhou') {
    unlike($thanks, qr/\Q$speaker\E\s*\(/, "winter archive does not guess a PAUSE ID for $speaker");
}
like($winter,qr{https://www.youtube.com/\@PerlCommunity},'winter archive links to the PCC YouTube channel');
like($winter,qr{begin uploading videos soon},'winter archive announces upcoming recordings');
like($winter,qr{https://perlcommunity.org/conference/winter2026.html},'winter archive links the schedule');
unlike($winter,qr{Register on Meetup|join Winter 2026},'winter archive has no obsolete signup call');
like($winter,qr{https://conference.perlcommunity.org/summer2027/},'winter archive links next conference');
# The shared news renderer must keep permalinks and feed discovery on conference,
# even if it is used in a future edition's template context.
for my $id(qw(conference winter2026)){
 my $html;
 $tt->process('news/list',{
  global=>{request=>{conference=>$id,language=>'en'},config=>{general_full_uri=>"https://conference.perlcommunity.org/$id/"}},
  news=>[{news_id=>42,title=>'Shared announcement',datetime=>'2026-11-16',user=>{}}],
  texts=>['<p>Announcement text</p>'],
  loc=>sub{$_[0]},date_format=>sub{'2026-11-16'},user_info=>sub{'Organizer'},
  make_uri=>sub{"/$id/".$_[0]},make_uri_info=>sub{"/$id/".join('/',@_)}
 },\$html) or die $tt->error;
 like($html,qr{href="/conference/news/42"},"$id: article permalink is shared");
 like($html,qr{type="application/atom\+xml"[^>]+href="/conference/atom/en\.xml"},"$id: shared Atom subscription");
 unlike($html,qr{href="/winter2026/(?:news|atom)},"$id: no edition news or feed destinations");
}
done_testing;
