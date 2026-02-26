package com.livetheoogway.service.cucina;

import com.fasterxml.jackson.annotation.JsonProperty;
import io.appform.dropwizard.sharding.config.ShardedHibernateFactory;
import io.dropwizard.Configuration;
import javax.validation.Valid;
import javax.validation.constraints.NotNull;
import lombok.Getter;
import lombok.Setter;

@Getter
@Setter
public class CucinaConfiguration extends Configuration {

    @Valid
    @NotNull
    @JsonProperty("shards")
    private ShardedHibernateFactory shards;
}
